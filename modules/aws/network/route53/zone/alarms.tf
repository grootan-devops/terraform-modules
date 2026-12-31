module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  providers = { aws = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-zone"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = { for key, alarm in local.alarms : key => alarm if !contains(local.private_alarm_keys, key) }
}

module "private_alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-zone-private"
  tags          = var.tags
  sns_topic_arn = var.alarms.private_sns_topic_arn
  alarms        = { for key, alarm in local.alarms : key => alarm if contains(local.private_alarm_keys, key) }
}
