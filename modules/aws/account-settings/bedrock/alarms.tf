module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-bedrock-account"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
