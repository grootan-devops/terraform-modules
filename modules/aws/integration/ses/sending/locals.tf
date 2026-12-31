locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  is_domain  = !strcontains(var.identity, "@")

  regions               = distinct(concat([local.region], var.global_endpoint == null ? [] : [var.global_endpoint.secondary_region]))
  arn_prefixes          = { for region in local.regions : region => "arn:${local.partition}:ses:${region}:${local.account_id}" }
  configuration_set_arn = "${local.arn_prefixes[local.region]}:configuration-set/${local.rendered_name}"

  https_policies = { required = "REQUIRE", open_only = "REQUIRE_OPEN_ONLY", optional = "OPTIONAL" }

  firehose_streams = { for label, destination in var.event_destinations : label => destination.firehose.stream_arn if destination.firehose != null }
  own_role         = length(local.firehose_streams) > 0 && var.role == null

  new_pool          = var.dedicated_ips == null ? false : var.dedicated_ips.type != null
  sending_pool_name = var.dedicated_ips == null ? null : local.new_pool ? aws_sesv2_dedicated_ip_pool.this[0].pool_name : var.dedicated_ips.pool_name

  template_names = { for label in keys(var.templates) : label => "${local.rendered_name}-${label}" }

  tenant_resources = merge([
    for tenant in var.tenants : merge(
      {
        "${tenant}/identity"          = { tenant = tenant, arn = aws_sesv2_email_identity.this.arn }
        "${tenant}/configuration-set" = { tenant = tenant, arn = aws_sesv2_configuration_set.this.arn }
      },
      {
        for label in keys(var.templates) : "${tenant}/template/${label}" => { tenant = tenant, arn = "${local.arn_prefixes[local.region]}:template/${local.template_names[label]}" }
      },
    )
  ]...)

  senders_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        for label, sender in var.senders : merge(
          {
            Sid       = label
            Effect    = "Allow"
            Principal = { AWS = sort(sender.arns) }
            Action    = ["ses:SendEmail", "ses:SendRawEmail"]
            Resource  = "${local.arn_prefixes[local.region]}:identity/${var.identity}"
          },
          length(sender.from_addresses) == 0 ? {} : { Condition = { StringLike = { "ses:FromAddress" = sort(sender.from_addresses) } } },
        )
      ],
      [
        for label, arn in var.cognito_user_pools : {
          Sid       = label
          Effect    = "Allow"
          Principal = { Service = "cognito-idp.${split(":", arn)[3]}.amazonaws.com" }
          Action    = ["ses:SendEmail", "ses:SendRawEmail"]
          Resource  = "${local.arn_prefixes[local.region]}:identity/${var.identity}"
          Condition = {
            StringEquals = { "aws:SourceAccount" = split(":", arn)[4] }
            ArnLike      = { "aws:SourceArn" = arn }
          }
        }
      ],
    )
  })

  sender_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "SendMail"
      Effect = "Allow"
      Action = ["ses:SendBulkEmail", "ses:SendEmail", "ses:SendRawEmail"]
      Resource = flatten([
        for prefix in values(local.arn_prefixes) : concat(
          ["${prefix}:identity/${aws_sesv2_email_identity.this.id}", "${prefix}:configuration-set/${aws_sesv2_configuration_set.this.configuration_set_name}"],
          [for name in values(local.template_names) : "${prefix}:template/${name}"],
        )
      ])
    }]
  })

  dkim_records = local.is_domain ? jsondecode(data.aws_cloudcontrolapi_resource.identity[0].properties) : null

  dns_records = merge(
    {
      for number in(local.is_domain ? [1, 2, 3] : []) : "dkim_${number}" => {
        name    = local.dkim_records["DkimDNSTokenName${number}"]
        type    = "CNAME"
        ttl     = 1800
        records = [local.dkim_records["DkimDNSTokenValue${number}"]]
      }
    },
    {
      for mail_from in(var.mail_from == null ? [] : [var.mail_from]) : "mail_from_mx" => {
        name    = mail_from.domain
        type    = "MX"
        ttl     = 1800
        records = ["10 feedback-smtp.${local.region}.amazonses.com"]
      }
    },
    {
      for mail_from in(var.mail_from == null ? [] : [var.mail_from]) : "mail_from_spf" => {
        name    = mail_from.domain
        type    = "TXT"
        ttl     = 1800
        records = ["v=spf1 include:amazonses.com ~all"]
      }
    },
    {
      for dmarc in(var.dmarc == null || !local.is_domain ? [] : [var.dmarc]) : "dmarc" => {
        name    = "_dmarc.${var.identity}"
        type    = "TXT"
        ttl     = 1800
        records = [join("; ", concat(["v=DMARC1", "p=${dmarc.policy}"], dmarc.report_address == null ? [] : ["rua=mailto:${dmarc.report_address}"]))]
      }
    },
    {
      for tracking in(var.tracking == null ? [] : [var.tracking]) : "tracking" => {
        name    = tracking.domain
        type    = "CNAME"
        ttl     = 1800
        records = [coalesce(tracking.cdn_domain_name, "r.${local.region}.awstrack.me")]
      }
    },
  )

  rates = {
    bounce_rate    = { metric = "Reputation.BounceRate", threshold = 0.02, problem = "bounce" }
    complaint_rate = { metric = "Reputation.ComplaintRate", threshold = 0.001, problem = "are reported as spam" }
  }

  alarms = {
    for key, rate in local.rates : key => {
      description         = "Too many mails of the configuration set ${local.rendered_name} ${rate.problem}. Stop the sender that causes it and clean its address list, before AWS stops all sending of the account. Threshold: ${lookup(var.alarms.thresholds, key, rate.threshold)}."
      namespace           = "AWS/SES"
      metric_name         = rate.metric
      dimensions          = { "ses:configuration-set" = aws_sesv2_configuration_set.this.configuration_set_name }
      statistic           = "Average"
      period              = 3600
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, rate.threshold)
      treat_missing_data  = "ignore"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
