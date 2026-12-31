module "alarms" {
  source = "../../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = "${var.name}-ses-receiving"
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = { for key, alarm in local.possible_alarms : key => alarm if var.alarms.create && !contains(var.alarms.disabled, key) }
}
