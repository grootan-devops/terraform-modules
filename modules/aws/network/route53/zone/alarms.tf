# DNSSEC metrics exist only while DNSSEC is on, so alarms.create without dnssec.create creates nothing.
module "alarms" {
  source   = "../../../observability/cloudwatch/alarm"
  for_each = var.alarms.create && var.dnssec.create ? toset(["this"]) : toset([])

  providers = {
    aws = aws.us_east_1
  }

  application   = var.application
  environment   = var.environment
  name          = var.name
  tags          = var.tags
  sns_topic_arn = var.alarms.sns_topic_arn
  alarms        = local.alarms
}

check "alarm_notifications" {
  assert {
    condition     = !(var.alarms.create && var.dnssec.create) || var.alarms.sns_topic_arn != null
    error_message = "alarms.create = true without alarms.sns_topic_arn: the alarms change state but notify no one. Set alarms.sns_topic_arn to a us-east-1 topic."
  }
}
