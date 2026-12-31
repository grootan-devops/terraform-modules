locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  rates = {
    bounce_rate    = { metric = "Reputation.BounceRate", threshold = 0.02, problem = "bounce" }
    complaint_rate = { metric = "Reputation.ComplaintRate", threshold = 0.001, problem = "are reported as spam" }
  }

  alarms = {
    for key, rate in local.rates : key => {
      description         = "${local.rendered_name}: too many mails of this account ${rate.problem}. Stop the sender that causes it and clean its address list, before AWS stops all sending. Threshold: ${lookup(var.alarms.thresholds, key, rate.threshold)}."
      namespace           = "AWS/SES"
      metric_name         = rate.metric
      statistic           = "Average"
      period              = 3600
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, rate.threshold)
      treat_missing_data  = "ignore"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
