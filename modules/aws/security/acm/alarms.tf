module "alarms" {
  source   = "../../observability/cloudwatch/alarm"
  for_each = var.alarms.create ? toset(["this"]) : toset([])

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

check "alarm_notifications" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create = true without alarms.sns_topic_arn: the alarm changes state but notifies no one. Set alarms.sns_topic_arn."
  }
}
