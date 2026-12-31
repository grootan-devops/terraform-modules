locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id  = data.aws_caller_identity.current.account_id
  partition   = data.aws_partition.current.partition
  region      = data.aws_region.current.region
  kms_key_arn = var.encryption == "customer_key" ? var.kms_key_arn : null

  archive_name = "${substr(local.rendered_name, 0, 57)}-${substr(sha1("${local.rendered_name}/${coalesce(local.kms_key_arn, "aws_key")}"), 0, 6)}"

  public      = var.connection.vpc_endpoint == null
  fips_region = can(regex("^(us|ca)-", local.region))
  fips        = var.fips || local.fips_region && (var.connection.type == "certificate" || var.connection.type == "password" && local.public)
  types       = { open = "OPEN", password = "AUTH", certificate = "MTLS" }

  recipient_domains   = sort([for recipient in var.allowed_recipients : recipient if startswith(recipient, "@")])
  recipient_addresses = sort([for recipient in var.allowed_recipients : recipient if !startswith(recipient, "@") && !startswith(recipient, "arn:") && recipient != "*"])
  recipient_lists     = sort([for recipient in var.allowed_recipients : recipient if startswith(recipient, "arn:")])

  address_list_arns = {
    for label, list in aws_cloudcontrolapi_resource.address_list : label => "arn:${local.partition}:ses:${local.region}:${local.account_id}:mailmanager-address-list/${list.id}"
  }

  recipient_checks = concat([
    for check in [
      { kind = "string", operator = "CONTAINS", values = contains(var.allowed_recipients, "*") ? ["@"] : [] },
      { kind = "string", operator = "ENDS_WITH", values = local.recipient_domains },
      { kind = "string", operator = "EQUALS", values = local.recipient_addresses },
    ] : check if length(check.values) > 0
    ],
    [for arn in concat(local.recipient_lists, [for label, list in var.address_lists : local.address_list_arns[label] if list.recipients == "allowed"]) : { kind = "list", operator = "IS_TRUE", values = [arn] }],
  )

  source_checks = length(var.allowed_sources) == 0 ? [[]] : [
    for check in [
      { kind = "ipv4", operator = "CIDR_MATCHES", values = sort([for range in var.allowed_sources : range if !strcontains(range, ":")]) },
      { kind = "ipv6", operator = "CIDR_MATCHES", values = sort([for range in var.allowed_sources : range if strcontains(range, ":")]) },
    ] : [check] if length(check.values) > 0
  ]

  tls_checks = var.tls == "optional" ? [] : [{ kind = "tls", operator = "MINIMUM_TLS_VERSION", values = ["TLS${replace(var.tls, ".", "_")}"] }]

  policy_statements = concat(
    [
      for check in [
        { kind = "ipv4", operator = "CIDR_MATCHES", values = sort([for range in var.blocked_sources : range if !strcontains(range, ":")]) },
        { kind = "ipv6", operator = "CIDR_MATCHES", values = sort([for range in var.blocked_sources : range if strcontains(range, ":")]) },
        { kind = "string", operator = "ENDS_WITH", values = sort([for recipient in var.blocked_recipients : recipient if startswith(recipient, "@")]) },
        { kind = "string", operator = "EQUALS", values = sort([for recipient in var.blocked_recipients : recipient if !startswith(recipient, "@")]) },
      ] : { action = "DENY", checks = [check] } if length(check.values) > 0
    ],
    [
      for label, list in var.address_lists : { action = "DENY", checks = [{ kind = "list", operator = "IS_TRUE", values = [local.address_list_arns[label]] }] } if list.recipients == "blocked"
    ],
    flatten([
      for recipient_check in local.recipient_checks : [
        for source_check in local.source_checks : { action = "ALLOW", checks = concat([recipient_check], source_check, local.tls_checks) }
      ]
    ]),
  )

  mail_domains = distinct([for recipient in concat(local.recipient_domains, local.recipient_addresses) : split("@", recipient)[1]])

  dns_records = {
    for domain in(var.connection.type == "open" && local.public ? local.mail_domains : []) : "mx_${replace(domain, ".", "_")}" => {
      name    = domain
      type    = "MX"
      ttl     = 1800
      records = ["10 ${aws_mailmanager_ingress_point.this.a_record}"]
    }
  }
}

locals {
  properties = merge(
    { for property in ["RECIPIENT", "MAIL_FROM", "HELO", "SENDER", "FROM", "SUBJECT", "TO", "CC"] : property => "string" },
    { for property in ["CN", "SERIAL_NUMBER", "SAN_RFC822_NAME", "SAN_DNS_NAME", "SAN_DIRECTORY_NAME", "SAN_UNIFORM_RESOURCE_IDENTIFIER", "SAN_IP_ADDRESS", "SAN_REGISTERED_ID"] : property => "certificate" },
    { for property in ["SPF", "DKIM"] : property => "verdict" },
    { for property in ["TLS", "TLS_WRAPPED", "READ_RECEIPT_REQUESTED"] : property => "boolean" },
    { DMARC_POLICY = "dmarc", SOURCE_IP = "ip", MESSAGE_SIZE = "number" },
  )

  text_operators = ["EQUALS", "NOT_EQUALS", "STARTS_WITH", "ENDS_WITH", "CONTAINS"]

  operators = {
    string      = local.text_operators
    header      = local.text_operators
    certificate = local.text_operators
    verdict     = ["EQUALS", "NOT_EQUALS"]
    dmarc       = ["EQUALS", "NOT_EQUALS"]
    boolean     = ["EQUALS"]
    ip          = ["CIDR_MATCHES", "NOT_CIDR_MATCHES"]
    number      = ["EQUALS", "NOT_EQUALS", "LESS_THAN", "GREATER_THAN", "LESS_THAN_OR_EQUAL", "GREATER_THAN_OR_EQUAL"]
    list        = ["IN_ADDRESS_LIST", "NOT_IN_ADDRESS_LIST"]
  }

  value_patterns = {
    string      = "^[\\s\\S]+$"
    header      = "^[\\s\\S]+$"
    certificate = "^[\\s\\S]+$"
    verdict     = "^(PASS|FAIL|GRAY|PROCESSING_FAILED)$"
    dmarc       = "^(NONE|QUARANTINE|REJECT)$"
    boolean     = "^(true|false)$"
    ip          = "^[0-9.]+/[0-9]+$"
    number      = "^[0-9]+$"
    list        = "^arn:aws[a-z-]*:ses:[a-z0-9-]+:[0-9]{12}:mailmanager-address-list/al-[a-z0-9]+$"
  }

  rules = [
    for rule in var.rules : {
      name    = rule.name
      actions = rule.actions

      checks = {
        for part, conditions in { conditions = rule.conditions, unless = rule.unless } : part => [
          for condition in conditions : {
            property = condition.property
            given    = condition.values
            values   = [for value in condition.values : contains(keys(var.address_lists), value) && strcontains(coalesce(condition.operator, "-"), "ADDRESS_LIST") ? local.address_list_arns[value] : value]
            kind     = strcontains(coalesce(condition.operator, "-"), "ADDRESS_LIST") ? "list" : startswith(upper(condition.property), "X-") ? "header" : lookup(local.properties, condition.property, "unknown")
            operator = coalesce(condition.operator, condition.property == "SOURCE_IP" ? "CIDR_MATCHES" : "EQUALS")
          }
        ]
      }
    }
  ]

  wrong_conditions = flatten([
    for rule in local.rules : [
      for part, checks in rule.checks : [
        for check in checks : "${rule.name}: ${check.property} ${check.operator} ${jsonencode(check.given)}" if !try(
          contains(local.operators[check.kind], check.operator) &&
          length(check.given) >= 1 && length(check.given) <= (contains(["boolean", "number", "list"], check.kind) ? 1 : 10) &&
          alltrue([for value in check.given : (can(regex(local.value_patterns[check.kind], value)) || check.kind == "list" && contains(keys(var.address_lists), value)) && length(value) <= 4096]) &&
          (check.kind != "ip" || alltrue([for value in check.given : cidrsubnet(value, 0, 0) == value])) &&
          (check.kind != "header" || can(regex("^[Xx]-[A-Za-z0-9-]+$", check.property)) && length(check.property) <= 256) &&
          (check.kind != "list" || contains(["RECIPIENT", "MAIL_FROM", "SENDER", "FROM", "TO", "CC"], check.property)),
        false)
      ]
    ]
  ])

  actions = flatten(var.rules[*].actions)

  s3_actions     = [for action in local.actions : action.s3 if action.s3 != null]
  sns_actions    = [for action in local.actions : action.sns if action.sns != null]
  lambda_actions = [for action in local.actions : action.lambda if action.lambda != null]
  send_actions   = [for action in local.actions : action.send if action.send != null]
  bounce_actions = [for action in local.actions : action.bounce if action.bounce != null]

  needs_role = length(local.s3_actions) + length(local.sns_actions) + length(local.lambda_actions) + length(local.send_actions) + length(local.bounce_actions) > 0
  own_role   = local.needs_role && var.role == null
  role_arn   = local.own_role ? module.role[0].arn : try(var.role.arn, null)

  s3_keys  = [for action in local.s3_actions : action.encrypted_bucket.kms_key_arn if action.encrypted_bucket != null]
  sns_keys = [for action in local.sns_actions : action.encrypted_topic.kms_key_arn if action.encrypted_topic != null]

  role_statements = merge(
    length(local.s3_actions) == 0 ? {} : {
      WriteMails = {
        actions    = ["s3:PutObject"]
        resources  = distinct([for action in local.s3_actions : "${action.bucket_arn}/${action.prefix == null ? "" : "${trimsuffix(action.prefix, "/")}/"}*"])
        conditions = []
      }
      FindBuckets = {
        actions    = ["s3:ListBucket"]
        resources  = distinct(local.s3_actions[*].bucket_arn)
        conditions = []
      }
    },
    length(local.s3_keys) == 0 ? {} : {
      EncryptMails = {
        actions    = ["kms:GenerateDataKey"]
        resources  = distinct(local.s3_keys)
        conditions = [{ test = "StringLike", variable = "kms:ViaService", values = ["s3.*.${data.aws_partition.current.dns_suffix}"] }]
      }
    },
    length(local.sns_actions) == 0 ? {} : {
      PublishMails = {
        actions    = ["sns:Publish"]
        resources  = distinct(local.sns_actions[*].topic_arn)
        conditions = []
      }
    },
    length(local.sns_keys) == 0 ? {} : {
      EncryptMessages = {
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources  = distinct(local.sns_keys)
        conditions = [{ test = "StringEquals", variable = "kms:ViaService", values = ["sns.${local.region}.${data.aws_partition.current.dns_suffix}"] }]
      }
    },
    length(local.lambda_actions) == 0 ? {} : {
      CallFunctions = {
        actions    = ["lambda:InvokeFunction"]
        resources  = distinct(local.lambda_actions[*].function_arn)
        conditions = []
      }
    },
    length(local.send_actions) == 0 ? {} : {
      SendMails = {
        actions    = ["ses:SendEmail", "ses:SendRawEmail"]
        resources  = distinct(flatten([for action in local.send_actions : concat(action.identity_arns, action.configuration_set_arns)]))
        conditions = []
      }
    },
    length(local.bounce_actions) == 0 ? {} : {
      SendBounces = {
        actions    = ["ses:SendBounce"]
        resources  = ["arn:${local.partition}:ses:${local.region}:${local.account_id}:identity/*"]
        conditions = [{ test = "StringEquals", variable = "ses:FromAddress", values = distinct(local.bounce_actions[*].sender) }]
      }
    },
  )
}

locals {
  alarm_keys = concat(["failed_actions"], [for label in keys(var.relays) : "${label}_rejected"])

  possible_alarms = merge(
    {
      failed_actions = {
        description         = "An action in the rules of ${local.rendered_name} failed, so a mail may not be stored or delivered. Turn on mail_logs with the type rules and look for action_failure."
        comparison_operator = "GreaterThanThreshold"
        threshold           = lookup(var.alarms.thresholds, "failed_actions", 0)
        evaluation_periods  = 1
        treat_missing_data  = "notBreaching"

        metric_queries = {
          total  = { namespace = "AWS/SES/MailManager", metric_name = "ActionSuccessful", dimensions = { RuleSetId = aws_mailmanager_rule_set.this.id }, stat = "SampleCount", period = 300 }
          good   = { namespace = "AWS/SES/MailManager", metric_name = "ActionSuccessful", dimensions = { RuleSetId = aws_mailmanager_rule_set.this.id }, stat = "Sum", period = 300 }
          failed = { expression = "total - good", label = "Failed actions", return_data = true }
        }
      }
    },
    {
      for label in keys(var.relays) : "${label}_rejected" => {
        description         = "The mail server of the relay ${label} of ${local.rendered_name} refused a mail. Look at its answer in mail_logs with the type rules, and check its login and the verified domains."
        comparison_operator = "GreaterThanThreshold"
        threshold           = lookup(var.alarms.thresholds, "${label}_rejected", 0)
        evaluation_periods  = 1
        treat_missing_data  = "notBreaching"

        metric_queries = {
          rejected = { namespace = "AWS/SES/MailManager", metric_name = "Rejected", dimensions = { RelayId = aws_mailmanager_relay.this[label].id }, stat = "Sum", period = 300, return_data = true }
        }
      }
    },
  )
}

locals {
  log_sources = {
    messages = { type = "APPLICATION_LOGS", arn = aws_mailmanager_ingress_point.this.arn }
    policy   = { type = "TRAFFIC_POLICY_DEBUG_LOGS", arn = aws_mailmanager_ingress_point.this.arn }
    rules    = { type = "APPLICATION_LOGS", arn = aws_mailmanager_rule_set.this.arn }
  }

  log_types  = var.mail_logs.create ? var.mail_logs.types : toset([])
  log_prefix = length(local.rendered_name) <= 47 ? local.rendered_name : "${substr(local.rendered_name, 0, 41)}-${substr(md5(local.rendered_name), 0, 5)}"
}
