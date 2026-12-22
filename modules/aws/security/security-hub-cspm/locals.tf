locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # No resource in this module has a tags argument in provider v6.75.0, so the standard 12
  # governance tags have nowhere to go (spec OQ-9, README).

  configuration_policy_ids = { for policy_key, policy in aws_securityhub_configuration_policy.this : policy_key => policy.id }
}
