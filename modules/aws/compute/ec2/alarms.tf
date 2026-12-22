module "alarms" {
  source = "../../observability/cloudwatch/alarm"
  count  = var.alarms.create ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarm_definitions
}

check "alarm_notifications" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create = true without alarms.sns_topic_arn: the alarms change state but notify no one. Set alarms.sns_topic_arn."
  }
}
