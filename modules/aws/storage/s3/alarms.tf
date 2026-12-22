module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms

  depends_on = [aws_s3_bucket_metric.this]
}

check "alarm_notifications" {
  assert {
    condition     = length(local.alarms) == 0 || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the alarms notify no one. Set alarms.sns_topic_arn to an SNS topic ARN."
  }
}
