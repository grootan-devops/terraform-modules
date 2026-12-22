module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application = var.application
  environment = var.environment
  # The table bucket name keeps alarm names unique across buckets that share a namespace and table name.
  name          = "${local.table_bucket_name}-${var.namespace}-${var.name}"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

check "alarm_notifications" {
  assert {
    condition     = length(local.alarms) == 0 || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the alarms notify no one. Set alarms.sns_topic_arn to an SNS topic ARN."
  }
}
