locals {
  rendered_name     = "${var.application}-${var.environment}-${var.name}"
  creates_log_group = var.query_logs.create && var.query_logs.destination == null

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  rule_vpcs = merge(
    merge([for rule_key, rule in var.rules : {
      for vpc_key, vpc_id in rule.vpc_ids : "${rule_key}/${vpc_key}" => { rule = rule_key, rule_id = null, vpc_id = vpc_id, shared = false }
    }]...),
    merge([for rule_key, rule in var.shared_rules : {
      for vpc_key, vpc_id in rule.vpc_ids : "${rule_key}/${vpc_key}" => { rule = null, rule_id = rule.rule_id, vpc_id = vpc_id, shared = true }
    }]...),
  )

  query_log_vpcs = merge(
    { for vpc_key, vpc_id in var.query_logs.vpc_ids : "own/${vpc_key}" => { config_id = null, vpc_id = vpc_id, shared = false } if var.query_logs.create },
    merge([for config_key, config in var.shared_query_logs : {
      for vpc_key, vpc_id in config.vpc_ids : "${config_key}/${vpc_key}" => { config_id = config.config_id, vpc_id = vpc_id, shared = true }
    }]...),
  )

  endpoint_alarms = {
    unhealthy_addresses = {
      metric_name         = "EndpointUnhealthyENICount"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      missing             = "notBreaching"
      text                = "has a network interface that AWS is repairing. Until then it answers fewer queries. Look at the endpoint in the Route 53 console, and at its subnets and security group."
    }
    healthy_addresses = {
      metric_name         = "EndpointHealthyENICount"
      statistic           = "Minimum"
      comparison_operator = "LessThanThreshold"
      missing             = "breaching"
      text                = "has fewer working network interfaces than addresses, so a zone may have no DNS. Look at the endpoint in the Route 53 console, and at its subnets."
    }
    capacity = {
      metric_name         = "ResolverEndpointCapacityStatus"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      missing             = "notBreaching"
      text                = "uses more than 50 percent (1) or 75 percent (2) of what one network interface can answer. Add subnets to the endpoint, or look for a client that asks too often."
    }
  }

  alarm_keys = flatten([for endpoint in keys(var.endpoints) : [for alarm in keys(local.endpoint_alarms) : "${endpoint}_${alarm}"]])

  thresholds = merge(
    merge([for key, endpoint in var.endpoints : {
      "${key}_unhealthy_addresses" = 1
      "${key}_healthy_addresses"   = length(endpoint.subnet_ids)
      "${key}_capacity"            = 1
    }]...),
    var.alarms.thresholds,
  )

  alarms = merge([
    for endpoint in keys(var.endpoints) : {
      for alarm_key, alarm in local.endpoint_alarms : "${endpoint}_${alarm_key}" => {
        description         = "Resolver endpoint ${local.rendered_name}-${endpoint} ${alarm.text}"
        namespace           = "AWS/Route53Resolver"
        metric_name         = alarm.metric_name
        dimensions          = { EndpointId = aws_route53_resolver_endpoint.this[endpoint].id }
        statistic           = alarm.statistic
        period              = 300
        evaluation_periods  = 2
        datapoints_to_alarm = 2
        comparison_operator = alarm.comparison_operator
        threshold           = local.thresholds["${endpoint}_${alarm_key}"]
        treat_missing_data  = alarm.missing
      } if var.alarms.create && !contains(var.alarms.disabled, "${endpoint}_${alarm_key}")
    }
  ]...)
}
