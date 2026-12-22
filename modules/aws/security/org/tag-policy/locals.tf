locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Optional keys are dropped when unset, so a key with no value list or no enforced_for
  # carries only tag_key.
  tag_entries = {
    for key, t in var.tag_keys : key => {
      for k, v in {
        tag_key      = { "@@assign" = key }
        tag_value    = t.allowed_values == null ? null : { "@@assign" = t.allowed_values }
        enforced_for = length(t.enforced_for) > 0 ? { "@@assign" = t.enforced_for } : null
      } : k => v if v != null
    }
  }

  policy_content = jsonencode({
    tags = local.tag_entries
  })
}
