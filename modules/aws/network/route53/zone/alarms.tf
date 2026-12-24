module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  providers = { aws = aws.us_east_1 }

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-zone"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}
