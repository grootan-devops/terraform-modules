# No count: alarms is an empty map when alarms.create is false, so the child creates nothing.
module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms_enabled
}

check "alarm_topic" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create = true without alarms.sns_topic_arn: the alarms change state but notify no one. Set alarms.sns_topic_arn."
  }
}
