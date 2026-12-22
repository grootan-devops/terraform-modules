module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms = { for key, definition in local.alarms : key => {
    description         = definition.description
    namespace           = definition.namespace
    metric_name         = definition.metric_name
    statistic           = definition.statistic
    comparison_operator = definition.comparison_operator
    threshold           = definition.threshold
    evaluation_periods  = definition.evaluation_periods
    period              = definition.period
    treat_missing_data  = definition.treat_missing_data
    dimensions          = definition.dimensions
  } }
}

check "alarm_notifications" {
  assert {
    condition     = length(local.alarms) == 0 || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the alarms notify no one. Set alarms.sns_topic_arn to an SNS topic ARN."
  }
}
