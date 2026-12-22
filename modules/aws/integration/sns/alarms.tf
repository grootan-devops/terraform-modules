module "alarms" {
  source = "../../observability/cloudwatch/alarm"

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarm_definitions
}

check "alarm_actions" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != null
    error_message = "alarms.create is true but alarms.sns_topic_arn is null, so the alarms of ${local.topic_name} have no action. Set alarms.sns_topic_arn to an operations topic."
  }
}

check "alarm_loop" {
  assert {
    condition     = !var.alarms.create || var.alarms.sns_topic_arn != local.topic_arn
    error_message = "alarms.sns_topic_arn is this module's own topic (${local.topic_arn}). A delivery failure alarm that publishes to the failing topic can loop or never reach anyone. Use a separate operations topic."
  }
}
