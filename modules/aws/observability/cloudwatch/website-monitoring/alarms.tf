module "alarms" {
  source = "../alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-website-monitoring"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
