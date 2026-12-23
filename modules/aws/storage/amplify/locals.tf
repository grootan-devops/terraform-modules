locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  possible_alarms = {
    server_errors = {
      problem    = "The app answers with server errors (5xx). Look at the last deployment, and at rewrites to an API."
      metric     = "5xxErrors"
      statistic  = "Sum"
      percentile = null
      threshold  = 10
    }
    client_errors = {
      problem    = "The app answers with client errors (4xx). Look for broken links in the access logs."
      metric     = "4xxErrors"
      statistic  = "Sum"
      percentile = null
      threshold  = null
    }
    latency = {
      problem    = "The app is slow: seconds to the first byte for the slowest 10 percent of requests. Look at caching and at the APIs that it calls."
      metric     = "Latency"
      statistic  = null
      percentile = "p90"
      threshold  = null
    }
    requests = {
      problem    = "The app gets more requests in 5 minutes than expected, and AWS charges for traffic. Look for bots in the access logs."
      metric     = "Requests"
      statistic  = "Sum"
      percentile = null
      threshold  = null
    }
  }

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = "${alarm.problem} Threshold: ${lookup(var.alarms.thresholds, key, alarm.threshold)}."
      namespace           = "AWS/AmplifyHosting"
      metric_name         = alarm.metric
      dimensions          = { App = aws_amplify_app.this.id }
      statistic           = alarm.statistic
      extended_statistic  = alarm.percentile
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
