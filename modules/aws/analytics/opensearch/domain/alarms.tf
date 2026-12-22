module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  sns_topic_arn = var.alarms.sns_topic_arn
  tags          = var.tags
  alarms        = local.alarms
}
