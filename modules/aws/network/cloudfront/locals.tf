locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  standard      = var.type == "standard"
  comment       = var.comment == null ? local.rendered_name : var.comment

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  managed_cache_policies = {
    optimized = "658327ea-f89d-4fab-a63d-7e88639e58f6"
    off       = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    origin    = "4cc15a8a-d715-48a4-82b8-cc0b614638fe"
  }

  managed_request_policies = {
    everything          = "216adef6-5c7f-47e4-b989-5492eafa07d3"
    everything_but_host = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
    cors_s3             = "88a5eaf4-2fd4-4709-b370-b4c650ea3fcf"
  }

  managed_response_policies = {
    security      = "67f7725c-6f97-4210-82d7-5512b31e9d03"
    cors          = "5cc3b908-e619-4b99-88e5-2cf7f45965bd"
    cors_security = "eaab4381-ed33-4a86-88ca-d9558dc6cd63"
  }

  origin_types = merge({ for label, origin in var.origins : label => origin.type }, { for label, group in var.origin_groups : label => var.origins[group.first].type })
  first_origin = keys(var.origins)[0]
  main_origin  = var.default_behavior.origin == null ? local.first_origin : var.default_behavior.origin
  index_file   = var.index_file != null ? var.index_file : local.origin_types[local.main_origin] == "s3" || var.single_page_app ? "index.html" : null

  access_controls = toset([for type in ["s3", "lambda"] : type if contains([for origin in values(var.origins) : origin.type], type)])
  vpc_origins     = { for label, origin in var.origins : label => origin if origin.type == "private" && origin.vpc_origin == null }
  vpc_origin_ids  = { for label, origin in var.origins : label => origin.vpc_origin != null ? origin.vpc_origin.id : aws_cloudfront_vpc_origin.this[label].id if origin.type == "private" }
  protocols       = { https = "https-only", http = "http-only", same = "match-viewer" }

  behaviors = [
    for behavior in concat([merge(var.default_behavior, { path = null })], var.behaviors) : merge(behavior, {
      target        = behavior.origin == null ? local.first_origin : behavior.origin
      allowed       = { read = ["GET", "HEAD"], read_options = ["GET", "HEAD", "OPTIONS"], all = ["GET", "HEAD", "OPTIONS", "PUT", "POST", "PATCH", "DELETE"] }[behavior.methods != null ? behavior.methods : local.origin_types[behavior.origin == null ? local.first_origin : behavior.origin] == "s3" ? "read" : "all"]
      viewer        = { redirect = "redirect-to-https", refuse = "https-only", allow = "allow-all" }[behavior.http]
      cache_name    = behavior.cache != null ? behavior.cache : local.origin_types[behavior.origin == null ? local.first_origin : behavior.origin] == "s3" ? "optimized" : "off"
      forward_name  = behavior.forward != null ? behavior.forward : local.origin_types[behavior.origin == null ? local.first_origin : behavior.origin] == "s3" ? null : "everything_but_host"
      response_name = behavior.response_headers == "none" ? null : behavior.response_headers
    })
  ]

  resolved_behaviors = [
    for behavior in local.behaviors : merge(behavior, {
      cache_policy_id    = contains(keys(local.managed_cache_policies), behavior.cache_name) ? local.managed_cache_policies[behavior.cache_name] : aws_cloudfront_cache_policy.this[behavior.cache_name].id
      request_policy_id  = behavior.forward_name == null ? null : contains(keys(local.managed_request_policies), behavior.forward_name) ? local.managed_request_policies[behavior.forward_name] : aws_cloudfront_origin_request_policy.this[behavior.forward_name].id
      response_policy_id = behavior.response_name == null ? null : contains(keys(local.managed_response_policies), behavior.response_name) ? local.managed_response_policies[behavior.response_name] : aws_cloudfront_response_headers_policy.this[behavior.response_name].id
      key_group_ids      = [for label in behavior.key_groups : aws_cloudfront_key_group.this[label].id]
      field_level_id     = behavior.field_encryption == null ? null : aws_cloudfront_field_level_encryption_config.this[behavior.field_encryption].id
      realtime_arn       = behavior.realtime_logs == null ? null : aws_cloudfront_realtime_log_config.this[behavior.realtime_logs].arn
    })
  ]

  error_pages = merge(
    var.error_pages,
    { for status in ["403", "404"] : status => { page = "/${local.index_file}", status = 200, cache_seconds = 0 } if var.single_page_app },
  )

  country_rule = length(var.countries.only) > 0 ? { type = "whitelist", codes = var.countries.only } : length(var.countries.except) > 0 ? { type = "blacklist", codes = var.countries.except } : { type = "none", codes = toset([]) }

  distribution_id  = local.standard ? aws_cloudfront_distribution.this[0].id : aws_cloudfront_multitenant_distribution.this[0].id
  distribution_arn = local.standard ? aws_cloudfront_distribution.this[0].arn : aws_cloudfront_multitenant_distribution.this[0].arn
  static_ips_id    = var.static_ips == null ? null : var.static_ips.existing != null ? var.static_ips.existing.id : aws_cloudfront_anycast_ip_list.this[0].id

  alarm_catalog = merge(
    {
      server_errors = { metric = "5xxErrorRate", statistic = "Average", threshold = 5, dimensions = { DistributionId = local.distribution_id }, text = "More than 5 percent of the requests to ${local.rendered_name} fail with a server error. Look at the origin: is it up, reachable for CloudFront, and is its certificate valid?" }
      client_errors = { metric = "4xxErrorRate", statistic = "Average", threshold = 25, dimensions = { DistributionId = local.distribution_id }, text = "Many requests to ${local.rendered_name} are refused or find nothing. Look for missing files after a release, a wrong bucket policy, or an attack." }
      slow_origin   = { metric = "OriginLatency", statistic = "Average", threshold = 3000, dimensions = { DistributionId = local.distribution_id }, text = "The origin of ${local.rendered_name} answers slowly. Look at its load, or let CloudFront keep more copies." }
    },
    { for label in keys(var.functions) : "function_errors_${label}" => { metric = "FunctionExecutionErrors", statistic = "Sum", threshold = 1, dimensions = { FunctionName = aws_cloudfront_function.this[label].name }, text = "The function ${label} of ${local.rendered_name} fails, and visitors see an error. Test it in the console with a real request, and go back to the last code." } },
  )

  alarm_keys = concat(["client_errors", "server_errors"], var.extra_metrics ? ["slow_origin"] : [], [for label in keys(var.functions) : "function_errors_${label}"])

  alarms = {
    for key in local.alarm_keys : key => {
      description         = local.alarm_catalog[key].text
      namespace           = "AWS/CloudFront"
      metric_name         = local.alarm_catalog[key].metric
      dimensions          = merge(local.alarm_catalog[key].dimensions, { Region = "Global" })
      statistic           = local.alarm_catalog[key].statistic
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_catalog[key].threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
