locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  network = length(var.network_load_balancer_arns) > 0

  principals = merge(var.allowed_principals, { for key in var.allow_all_principals ? ["everyone"] : [] : key => "*" })

  possible_alarms = {
    rst_packets_sent = {
      problem   = "Service ${local.rendered_name} resets more connections than expected. Check the health of the targets."
      metric    = "RstPacketsSent"
      operator  = "GreaterThanThreshold"
      statistic = "Sum"
      periods   = 3
      missing   = "notBreaching"
    }
    endpoints_count = {
      problem   = "Service ${local.rendered_name} has fewer connected endpoints than expected. Check the endpoint connections of the service."
      metric    = "EndpointsCount"
      operator  = "LessThanThreshold"
      statistic = "Maximum"
      periods   = 3
      missing   = "breaching"
    }
  }

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${var.alarms.thresholds[key]}."
      comparison_operator = alarm.operator
      threshold           = var.alarms.thresholds[key]
      evaluation_periods  = alarm.periods
      datapoints_to_alarm = alarm.periods
      treat_missing_data  = alarm.missing
      namespace           = "AWS/PrivateLinkServices"
      metric_name         = alarm.metric
      dimensions          = { "Service Id" = aws_vpc_endpoint_service.this.id }
      statistic           = alarm.statistic
      period              = 300
    } if var.alarms.create && !contains(var.alarms.disabled, key) && contains(keys(var.alarms.thresholds), key)
  }
}
