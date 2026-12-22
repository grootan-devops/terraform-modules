module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = local.alarm_sns_topic_arn
  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}

check "alarm_notifications" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the alarms have no actions and notify nobody. Set alarms.sns_topic_arn."
  }
}
