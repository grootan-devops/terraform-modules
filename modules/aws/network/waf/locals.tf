locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  scope         = upper(var.scope)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  managed_rule_sets = {
    anti_ddos        = { name = "AWSManagedRulesAntiDDoSRuleSet", priority = 100, capacity = 50 }
    ip_reputation    = { name = "AWSManagedRulesAmazonIpReputationList", priority = 210, capacity = 25 }
    anonymous_ip     = { name = "AWSManagedRulesAnonymousIpList", priority = 220, capacity = 50 }
    known_bad_inputs = { name = "AWSManagedRulesKnownBadInputsRuleSet", priority = 230, capacity = 200 }
    common           = { name = "AWSManagedRulesCommonRuleSet", priority = 240, capacity = 700 }
    admin_protection = { name = "AWSManagedRulesAdminProtectionRuleSet", priority = 250, capacity = 100 }
    sql_database     = { name = "AWSManagedRulesSQLiRuleSet", priority = 260, capacity = 200 }
    linux            = { name = "AWSManagedRulesLinuxRuleSet", priority = 270, capacity = 200 }
    posix            = { name = "AWSManagedRulesUnixRuleSet", priority = 280, capacity = 100 }
    windows          = { name = "AWSManagedRulesWindowsRuleSet", priority = 290, capacity = 200 }
    php              = { name = "AWSManagedRulesPHPRuleSet", priority = 300, capacity = 100 }
    wordpress        = { name = "AWSManagedRulesWordPressRuleSet", priority = 310, capacity = 100 }
    account_creation = { name = "AWSManagedRulesACFPRuleSet", priority = 400, capacity = 50 }
    account_takeover = { name = "AWSManagedRulesATPRuleSet", priority = 410, capacity = 50 }
    bot_control      = { name = "AWSManagedRulesBotControlRuleSet", priority = 420, capacity = 50 }
  }

  ip_lists = merge(
    { for version, ranges in { ipv4 = [for range in var.allowed_ips : range if !strcontains(range, ":")], ipv6 = [for range in var.allowed_ips : range if strcontains(range, ":")] } : "allowed-${version}" => { version = version, ranges = ranges } if length(ranges) > 0 },
    { for version, ranges in { ipv4 = [for range in var.blocked_ips : range if !strcontains(range, ":")], ipv6 = [for range in var.blocked_ips : range if strcontains(range, ":")] } : "blocked-${version}" => { version = version, ranges = ranges } if length(ranges) > 0 },
    merge([for key, list in var.ip_sets : {
      for version, ranges in { ipv4 = [for range in list : range if !strcontains(range, ":")], ipv6 = [for range in list : range if strcontains(range, ":")] } : "set-${key}-${version}" => { version = version, ranges = ranges } if length(ranges) > 0
    }]...),
  )

  ip_header_json  = var.client_ip_header == null ? "" : ",\"IPSetForwardedIPConfig\":${jsonencode({ HeaderName = var.client_ip_header, FallbackBehavior = "NO_MATCH", Position = "FIRST" })}"
  geo_header_json = var.client_ip_header == null ? "" : ",\"ForwardedIPConfig\":${jsonencode({ HeaderName = var.client_ip_header, FallbackBehavior = "NO_MATCH" })}"

  ip_statements = {
    for key in keys(local.ip_lists) : key => "{\"IPSetReferenceStatement\":{\"ARN\":${jsonencode(aws_wafv2_ip_set.this[key].arn)}${local.ip_header_json}}}"
  }

  condition_values = {
    for name, rule in var.rules : name => [
      for condition in rule.conditions : (
        condition.field == "country" ? ["{\"GeoMatchStatement\":{\"CountryCodes\":${jsonencode(condition.values)}${local.geo_header_json}}}"] :
        condition.field == "asn" ? ["{\"AsnMatchStatement\":{\"AsnList\":${jsonencode([for number in condition.values : tonumber(number)])}${local.geo_header_json}}}"] :
        condition.field == "label" ? [for label in condition.values : jsonencode({ LabelMatchStatement = { Scope = "LABEL", Key = label } })] :
        condition.field == "ip" ? flatten([for set in condition.values : [for key, statement in local.ip_statements : statement if startswith(key, "set-${set}-ipv")]]) :
        condition.compare == "sql_injection" ? ["{\"SqliMatchStatement\":{\"SensitivityLevel\":\"LOW\",${local.field_json["${name}/${index(rule.conditions, condition)}"]}}}"] :
        condition.compare == "cross_site_scripting" ? ["{\"XssMatchStatement\":{${local.field_json["${name}/${index(rule.conditions, condition)}"]}}}"] :
        condition.compare == "larger_than" ? [for size in condition.values : "{\"SizeConstraintStatement\":{\"ComparisonOperator\":\"GT\",\"Size\":${tonumber(size)},${local.field_json["${name}/${index(rule.conditions, condition)}"]}}}"] :
        condition.compare == "regex" ? [for pattern in condition.values : "{\"RegexMatchStatement\":{\"RegexString\":${jsonencode(pattern)},${local.field_json["${name}/${index(rule.conditions, condition)}"]}}}"] :
        [for text in condition.values : "{\"ByteMatchStatement\":{\"SearchString\":${jsonencode(condition.case_sensitive ? text : lower(text))},\"PositionalConstraint\":\"${local.comparisons[condition.compare]}\",${local.field_json["${name}/${index(rule.conditions, condition)}"]}}}"]
      )
    ]
  }

  comparisons = { equals = "EXACTLY", starts_with = "STARTS_WITH", ends_with = "ENDS_WITH", contains = "CONTAINS", contains_word = "CONTAINS_WORD" }

  fields = {
    path    = "{\"UriPath\":{}}"
    query   = "{\"QueryString\":{}}"
    method  = "{\"Method\":{}}"
    body    = "{\"Body\":{\"OversizeHandling\":\"CONTINUE\"}}"
    ja4     = "{\"JA4Fingerprint\":{\"FallbackBehavior\":\"NO_MATCH\"}}"
    cookies = "{\"Cookies\":{\"MatchPattern\":{\"All\":{}},\"MatchScope\":\"VALUE\",\"OversizeHandling\":\"CONTINUE\"}}"
  }

  field_json = merge([
    for name, rule in var.rules : {
      for position, condition in rule.conditions : "${name}/${position}" => "\"FieldToMatch\":${startswith(condition.field, "header:") ? jsonencode({ SingleHeader = { Name = lower(trimprefix(condition.field, "header:")) } }) : startswith(condition.field, "query:") ? jsonencode({ SingleQueryArgument = { Name = lower(trimprefix(condition.field, "query:")) } }) : lookup(local.fields, condition.field, "{}")},\"TextTransformations\":[{\"Priority\":0,\"Type\":\"${condition.case_sensitive || condition.compare == "larger_than" || condition.field == "ja4" ? "NONE" : "LOWERCASE"}\"}]"
    }
  ]...)

  condition_statements = {
    for name, conditions in local.condition_values : name => [
      for position, statements in conditions : (
        var.rules[name].conditions[position].not ? "{\"NotStatement\":{\"Statement\":${length(statements) == 1 ? statements[0] : "{\"OrStatement\":{\"Statements\":[${join(",", statements)}]}}"}}}" :
        length(statements) == 1 ? statements[0] : "{\"OrStatement\":{\"Statements\":[${join(",", statements)}]}}"
      )
    ]
  }

  path_statements = {
    for name, limit in var.rate_limits : name => [
      for path in limit.paths : jsonencode({ ByteMatchStatement = { SearchString = lower(path), PositionalConstraint = "STARTS_WITH", FieldToMatch = { UriPath = {} }, TextTransformations = [{ Priority = 0, Type = "LOWERCASE" }] } })
    ]
  }

  rate_statements = {
    for name, limit in var.rate_limits : name => join("", [
      "{\"RateBasedStatement\":{\"Limit\":${limit.limit},\"EvaluationWindowSec\":${limit.window_seconds},\"AggregateKeyType\":\"${var.client_ip_header == null ? "IP" : "FORWARDED_IP"}\"",
      local.geo_header_json,
      length(limit.paths) == 0 ? "" : ",\"ScopeDownStatement\":${length(limit.paths) == 1 ? local.path_statements[name][0] : "{\"OrStatement\":{\"Statements\":[${join(",", local.path_statements[name])}]}}"}",
      "}}",
    ])
  }

  block_json = var.block_page == null ? "{\"Block\":{}}" : jsonencode({
    Block = {
      CustomResponse = merge(
        { ResponseCode = var.block_page.status, CustomResponseBodyKey = "block-page" },
        { for key in ["ResponseHeaders"] : key => [for name, text in var.block_page.headers : { Name = name, Value = text }] if length(var.block_page.headers) > 0 },
      )
    }
  })

  default_block_page = [for page in var.block_page[*] : page if page.for_default_action]

  actions = {
    block     = local.block_json
    allow     = "{\"Allow\":{}}"
    count     = "{\"Count\":{}}"
    captcha   = "{\"Captcha\":{}}"
    challenge = "{\"Challenge\":{}}"
  }

  own_rules = concat(
    [for key in ["allowed-ipv4", "allowed-ipv6"] : { name = key, action = "allow", labels = [], headers = {}, statement = try(local.ip_statements[key], "") } if contains(keys(local.ip_lists), key)],
    [for key in ["blocked-ipv4", "blocked-ipv6"] : { name = key, action = "block", labels = [], headers = {}, statement = try(local.ip_statements[key], "") } if contains(keys(local.ip_lists), key)],
    length(var.blocked_countries) == 0 ? [] : [{ name = "blocked-countries", action = "block", labels = [], headers = {}, statement = "{\"GeoMatchStatement\":{\"CountryCodes\":${jsonencode(sort(var.blocked_countries))}${local.geo_header_json}}}" }],
    length(var.only_countries) == 0 ? [] : [{ name = "only-countries", action = "block", labels = [], headers = {}, statement = "{\"NotStatement\":{\"Statement\":{\"GeoMatchStatement\":{\"CountryCodes\":${jsonencode(sort(var.only_countries))}${local.geo_header_json}}}}}" }],
    [for name, limit in var.rate_limits : { name = "rate-${name}", action = limit.action, labels = [], headers = {}, statement = local.rate_statements[name] }],
    [for entry in sort([for name, rule in var.rules : format("%010d|%s", rule.priority, name)]) : {
      name      = split("|", entry)[1]
      action    = var.rules[split("|", entry)[1]].action
      labels    = var.rules[split("|", entry)[1]].labels
      headers   = var.rules[split("|", entry)[1]].insert_headers
      statement = length(local.condition_statements[split("|", entry)[1]]) == 1 ? local.condition_statements[split("|", entry)[1]][0] : "{\"AndStatement\":{\"Statements\":[${join(",", local.condition_statements[split("|", entry)[1]])}]}}"
    }],
    length(var.upload_paths) == 0 ? [] : [{ name = "large-bodies", action = try(var.managed_rules.common.count_only, false) ? "count" : "block", labels = [], headers = {}, statement = local.large_body_statement }],
  )

  upload_path_statements = [
    for path in var.upload_paths : jsonencode({ ByteMatchStatement = { SearchString = lower(path), PositionalConstraint = "STARTS_WITH", FieldToMatch = { UriPath = {} }, TextTransformations = [{ Priority = 0, Type = "LOWERCASE" }] } })
  ]

  large_body_statement = join("", [
    "{\"AndStatement\":{\"Statements\":[",
    jsonencode({ SizeConstraintStatement = { ComparisonOperator = "GT", Size = 8192, FieldToMatch = { Body = { OversizeHandling = "MATCH" } }, TextTransformations = [{ Priority = 0, Type = "NONE" }] } }),
    ",{\"NotStatement\":{\"Statement\":",
    length(local.upload_path_statements) == 1 ? local.upload_path_statements[0] : "{\"OrStatement\":{\"Statements\":[${join(",", local.upload_path_statements)}]}}",
    "}}]}}",
  ])

  anti_ddos_defaults = {
    block_sensitivity     = "LOW"
    challenge             = true
    challenge_sensitivity = "HIGH"
    challenge_exempt      = ["\\/api(\\/|$)|\\.(aac|avi|css|gif|jpe?g|js|mp[34]|ogg|otf|pdf|png|tiff?|ttf|webm|webp|woff2?)$"]
  }

  scope_patterns = {
    for key, set in var.managed_rules : key => "^(${join("|", [for path in concat(set.paths, set.except_paths) : replace(lower(path), ".", "\\.")])})" if length(set.paths) + length(set.except_paths) > 0
  }

  managed_actions = {
    for key, set in var.managed_rules : key => merge(key == "common" && length(var.upload_paths) > 0 ? { SizeRestrictions_BODY = "count" } : {}, set.actions)
  }

  own_rules_json = "[${join(",", [
    for position, rule in local.own_rules : join("", [
      "{\"Name\":${jsonencode(rule.name)},\"Priority\":${position},\"Action\":${length(rule.headers) == 0 ? local.actions[rule.action] : jsonencode({ (title(rule.action)) = { CustomRequestHandling = { InsertHeaders = [for name, text in rule.headers : { Name = name, Value = text }] } } })},\"Statement\":${rule.statement},",
      length(rule.labels) == 0 ? "" : "\"RuleLabels\":${jsonencode([for label in rule.labels : { Name = label }])},",
      "\"VisibilityConfig\":${jsonencode({ CloudWatchMetricsEnabled = true, MetricName = rule.name, SampledRequestsEnabled = true })}}",
    ])
  ])}]"

  has_own_rules = length(var.allowed_ips) + length(var.blocked_ips) + length(var.blocked_countries) + length(var.only_countries) + length(var.rate_limits) + length(var.rules) + length(var.upload_paths) > 0

  capacity = sum(concat([0], [for key in keys(var.managed_rules) : local.managed_rule_sets[key].capacity], [for key in keys(local.scope_patterns) : 13], local.has_own_rules ? [var.own_rules_capacity] : []))

  alarm_keys = ["allowed_requests", "blocked_requests"]

  alarms = {
    for key in local.alarm_keys : key => {
      description         = key == "blocked_requests" ? "WAF ${local.rendered_name} blocks more requests than you expect. It is an attack, or a rule that hits good visitors: look at the sampled requests and at the logs." : "WAF ${local.rendered_name} lets more requests in than you expect. Look for an attack that no rule matches, and add a rate limit."
      namespace           = "AWS/WAFV2"
      metric_name         = key == "blocked_requests" ? "BlockedRequests" : "AllowedRequests"
      dimensions          = merge({ WebACL = local.rendered_name, Rule = "ALL" }, var.scope == "cloudfront" ? {} : { Region = data.aws_region.current.region })
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = var.alarms.thresholds[key]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && contains(keys(var.alarms.thresholds), key) && !contains(var.alarms.disabled, key)
  }
}
