locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  region = data.aws_region.current.region

  personal_data_types = [
    "ADDRESS", "AGE", "AWS_ACCESS_KEY", "AWS_SECRET_KEY", "CA_HEALTH_NUMBER", "CA_SOCIAL_INSURANCE_NUMBER", "CREDIT_DEBIT_CARD_CVV",
    "CREDIT_DEBIT_CARD_EXPIRY", "CREDIT_DEBIT_CARD_NUMBER", "DRIVER_ID", "EMAIL", "INTERNATIONAL_BANK_ACCOUNT_NUMBER", "IP_ADDRESS",
    "LICENSE_PLATE", "MAC_ADDRESS", "NAME", "PASSWORD", "PHONE", "PIN", "SWIFT_CODE", "UK_NATIONAL_HEALTH_SERVICE_NUMBER",
    "UK_NATIONAL_INSURANCE_NUMBER", "UK_UNIQUE_TAXPAYER_REFERENCE_NUMBER", "URL", "USERNAME", "US_BANK_ACCOUNT_NUMBER",
    "US_BANK_ROUTING_NUMBER", "US_INDIVIDUAL_TAX_IDENTIFICATION_NUMBER", "US_PASSPORT_NUMBER", "US_SOCIAL_SECURITY_NUMBER",
    "VEHICLE_IDENTIFICATION_NUMBER",
  ]

  actions         = { block = "BLOCK", mask = "ANONYMIZE", detect = "NONE", off = "NONE" }
  action_strength = ["block", "mask", "detect", "off"]

  content_filters = {
    for type in ["HATE", "INSULTS", "MISCONDUCT", "PROMPT_ATTACK", "SEXUAL", "VIOLENCE"] : type => {
      input           = try(var.guardrail.content_filters[type].input, "block")
      output          = type == "PROMPT_ATTACK" ? "off" : try(coalesce(var.guardrail.content_filters[type].output), "block")
      strength        = try(var.guardrail.content_filters[type].strength, "HIGH")
      output_strength = try(coalesce(var.guardrail.content_filters[type].output_strength, var.guardrail.content_filters[type].strength), "HIGH")
      content         = sort(try(var.guardrail.content_filters[type].content, ["TEXT"]))
    } if var.guardrail != null
  }

  active_filters = { for type, filter in local.content_filters : type => filter if !(filter.input == "off" && filter.output == "off") }

  denied_topics = { for name, topic in try(var.guardrail.denied_topics, {}) : name => { definition = topic.definition, examples = sort(topic.examples) } }

  personal_data = {
    for type, rule in try(var.guardrail.personal_data, {}) : type => merge(rule, {
      strongest = [for action in local.action_strength : action if contains([rule.input, rule.output], action)][0]
    })
  }

  patterns = {
    for name, rule in try(var.guardrail.patterns, {}) : name => merge(rule, {
      description = coalesce(rule.description, "Pattern ${name}")
      strongest   = [for action in local.action_strength : action if contains([rule.input, rule.output], action)][0]
    })
  }

  blocked_words = sort(try(var.guardrail.blocked_words.words, []))
  grounding     = { for type, threshold in { GROUNDING = try(var.guardrail.grounding_check.grounding, null), RELEVANCE = try(var.guardrail.grounding_check.relevance, null) } : type => threshold if threshold != null }

  rules_code = substr(sha256(jsonencode([
    try([var.guardrail.blocked_input_message, var.guardrail.blocked_output_message, var.guardrail.tier, var.guardrail.cross_region, var.guardrail.profanity], []),
    local.active_filters, local.denied_topics, local.personal_data, local.patterns, local.grounding,
    local.blocked_words, try([var.guardrail.blocked_words.input, var.guardrail.blocked_words.output], []), var.kms_key_arn,
  ])), 0, 8)

  profile_sources = {
    "au.guardrail.v1:0" = { ap-southeast-2 = ["ap-southeast-2"] }
    "apac.guardrail.v1:0" = merge(
      { for region in local.apac_regions : region => local.apac_regions if region != "ap-northeast-3" },
      {
        ap-east-2      = setunion(local.apac_wide_regions, ["ap-east-2", "ap-southeast-3"])
        ap-southeast-3 = setunion(local.apac_wide_regions, ["ap-southeast-3"])
        ap-southeast-4 = local.apac_wide_regions
        ap-southeast-5 = setunion(local.apac_wide_regions, ["ap-southeast-3", "ap-southeast-5"])
        ap-southeast-7 = setunion(local.apac_wide_regions, ["ap-southeast-3", "ap-southeast-7"])
        me-central-1   = setunion(local.apac_wide_regions, ["ap-southeast-3", "me-central-1"])
      }
    )
    "ca.guardrail.v1:0" = { ca-central-1 = ["ca-central-1", "ca-west-1"] }
    "eu.guardrail.v1:0" = merge(
      { for region in local.eu_regions : region => local.eu_regions },
      {
        eu-south-1   = setunion(local.eu_regions, ["eu-south-1"])
        eu-south-2   = setunion(local.eu_regions, ["eu-south-2"])
        il-central-1 = setunion(local.eu_regions, ["eu-south-1", "il-central-1"])
      }
    )
    "uk.guardrail.v1:0" = { eu-west-2 = ["eu-west-2"] }
    "us.guardrail.v1:0" = merge(
      { for region in local.us_regions : region => local.us_regions },
      { us-west-1 = setunion(local.us_regions, ["us-west-1"]) }
    )
    "us-gov.guardrail.v1:0" = { for region in ["us-gov-east-1", "us-gov-west-1"] : region => ["us-gov-east-1", "us-gov-west-1"] }
  }

  apac_regions      = ["ap-northeast-1", "ap-northeast-2", "ap-northeast-3", "ap-south-1", "ap-southeast-1", "ap-southeast-2"]
  apac_wide_regions = setunion(local.apac_regions, ["ap-south-2", "ap-southeast-4"])
  eu_regions        = ["eu-central-1", "eu-north-1", "eu-west-1", "eu-west-3"]
  us_regions        = ["us-east-1", "us-east-2", "us-west-2"]

  standard        = try(var.guardrail.tier == "STANDARD", false)
  default_profile = try([for profile in ["au.guardrail.v1:0", "apac.guardrail.v1:0", "ca.guardrail.v1:0", "eu.guardrail.v1:0", "uk.guardrail.v1:0", "us.guardrail.v1:0", "us-gov.guardrail.v1:0"] : profile if contains(keys(local.profile_sources[profile]), local.region)][0], "")
  profile         = try(var.guardrail.cross_region.profile, local.default_profile)
  own_regions     = try(var.guardrail.cross_region.regions, [])
  profile_regions = toset(!local.standard ? [] : length(local.own_regions) > 0 ? local.own_regions : try(local.profile_sources[local.profile][local.region], []))
  shared_profiles = var.share_guardrail_profiles && var.shared_with != null ? local.profile_regions : toset([])

  guardrail_arn   = one(aws_bedrock_guardrail.this[*].guardrail_arn)
  guardrail_place = try(split(":", local.guardrail_arn), [])
  profile_arns    = { for region in local.profile_regions : region => "arn:${local.guardrail_place[1]}:bedrock:${region}:${local.guardrail_place[4]}:guardrail-profile/${local.profile}" }
  shared_paths    = [for unit in sort(try(var.shared_with.unit_ids, [])) : "${var.shared_with.organization_id}/*/${unit}/*"]
  shared_condition = {
    for test, key in {
      StringEquals             = { "aws:PrincipalOrgID" = try(var.shared_with.organization_id, null) }
      "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = local.shared_paths }
    } : test => key if test == "StringEquals" || length(local.shared_paths) > 0
  }

  guardrail_policy_json = var.guardrail == null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "ApplyGuardrail"
        Effect   = "Allow"
        Action   = ["bedrock:ApplyGuardrail"]
        Resource = concat([local.guardrail_arn], values(local.profile_arns))
      }],
      [for key in data.aws_kms_key.this : {
        Sid      = "DecryptGuardrail"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = [var.kms_key_arn]
      }]
    )
  })

  global_model_arns = {
    for label, model in var.models : label => [
      for region in ["", split(":", model.model_arn)[3]] : "arn:${split(":", model.model_arn)[1]}:bedrock:${region}::foundation-model/${split("inference-profile/global.", model.model_arn)[1]}"
    ] if strcontains(model.model_arn, ":inference-profile/global.")
  }

  alarm_metrics = {
    client_errors = { metric = "InvocationClientErrors", function = "SUM", threshold = 5, text = "Calls of the guardrail fail because of the caller: a missing permission, a deleted version or a wrong request. Look at the error in the app and at guardrail_policy_json." }
    interventions = { metric = "InvocationsIntervened", function = "SUM", threshold = null, text = "The guardrail stopped or masked more than normal. Look for an attack, or for a rule that is too strict." }
    latency       = { metric = "InvocationLatency", function = "AVG", threshold = null, text = "The guardrail is slow. Look at the size of the texts and at the AWS Health Dashboard." }
    server_errors = { metric = "InvocationServerErrors", function = "SUM", threshold = 5, text = "AWS cannot check texts with the guardrail. Retry, and look at the AWS Health Dashboard." }
    text_units    = { metric = "TextUnitCount", function = "SUM", threshold = null, text = "The guardrail checks more text than normal, which costs money. Look for the app that sends it." }
    throttled     = { metric = "InvocationThrottles", function = "SUM", threshold = 0, text = "AWS refuses calls of the guardrail because of a quota. Send less, or ask for more in Service Quotas." }
  }

  alarms = {
    for key, alarm in local.alarm_metrics : key => {
      description         = "${alarm.text} Guardrail ${local.guardrail_name}."
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      evaluation_periods  = 3
      datapoints_to_alarm = 2
      treat_missing_data  = "notBreaching"
      metric_queries      = { q1 = { expression = "SELECT ${alarm.function}(${alarm.metric}) FROM \"AWS/Bedrock/Guardrails\" WHERE GuardrailArn = '${local.guardrail_arn}'", period = 300, return_data = true } }
    } if var.alarms.create && var.guardrail != null && !contains(var.alarms.disabled, key) && lookup(var.alarms.thresholds, key, alarm.threshold) != null
  }

  guardrail_name = try(coalesce(var.guardrail.name, local.rendered_name), local.rendered_name)
}
