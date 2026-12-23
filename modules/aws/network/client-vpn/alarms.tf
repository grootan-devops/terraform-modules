module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-client-vpn"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = merge(local.metric_alarms, local.client_connect_alarms)
}
