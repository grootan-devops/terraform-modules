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

  mute_rule_names = {
    for key in keys(var.mute_rules) : key => "${local.rendered_name}-${key}"
  }

  # A per-alarm alarm_actions or ok_actions list replaces this default.
  default_actions = var.sns_topic_arn == null ? [] : [var.sns_topic_arn]
}
