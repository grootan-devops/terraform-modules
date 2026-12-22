module "alarms" {
  source = "../../../observability/cloudwatch/alarm"
  count  = var.alarms.create ? 1 : 0

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
