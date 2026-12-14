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

  # A per-alarm alarm_actions or ok_actions list replaces this default.
  default_actions = var.sns_topic_arn == null ? [] : [var.sns_topic_arn]

  # Whitespace runs are tokens too, so joining the tokens back keeps the caller's spacing.
  rule_tokens = {
    for key, alarm in var.alarms : key => regexall("\\s+|[A-Za-z_][A-Za-z0-9_]*|[0-9]+%?|[(),]", alarm.alarm_rule)
  }

  child_refs = {
    for key, alarm in var.alarms : key => {
      for child, value in alarm.child_alarms : child => "\"${value}\""
    }
  }

  # Only whole tokens that are child keys are replaced; keywords are upper case and keys lower case.
  rendered_rules = {
    for key, tokens in local.rule_tokens : key => join("", [
      for token in tokens : contains(keys(local.child_refs[key]), token) ? local.child_refs[key][token] : token
    ])
  }
}
