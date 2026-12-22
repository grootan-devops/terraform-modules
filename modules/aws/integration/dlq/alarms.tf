module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

check "alarm_topic" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the DLQ alarms for ${local.queue_name} notify no one. Set alarms.sns_topic_arn to an SNS topic ARN."
  }
}
