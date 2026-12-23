locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  alarm_names = {
    for key in keys(var.alarms) : key => "${local.rendered_name}-${key}"
  }

  composite_alarm_names = {
    for key in keys(var.composite_alarms) : key => "${local.rendered_name}-${key}"
  }

  composite_references = {
    for key, alarm in var.composite_alarms : key => merge(
      { for child in keys(var.alarms) : child => aws_cloudwatch_metric_alarm.this[child].alarm_name },
      alarm.other_alarms,
    )
  }

  composite_rules = {
    for key, alarm in var.composite_alarms : key => join("", [
      for token in regexall("[^A-Za-z0-9_-]+|[A-Za-z0-9_-]+", alarm.rule) :
      contains(keys(local.composite_references[key]), token) ? "\"${local.composite_references[key][token]}\"" : token
    ])
  }

  mute_rule_names = {
    for key in keys(var.mute_rules) : key => "${local.rendered_name}-${key}"
  }

  default_actions = var.sns_topic_arn == null ? [] : [var.sns_topic_arn]
}
