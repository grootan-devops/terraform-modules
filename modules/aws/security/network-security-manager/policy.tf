resource "aws_networksecuritymanager_policy" "this" {
  for_each = var.policies

  name          = local.names.policies[each.key]
  description   = each.value.description
  firewall_type = each.value.firewall_type
  priority      = each.value.priority
  tags          = merge(var.tags, local.governance_tags, { Name = local.names.policies[each.key] })

  configuration {
    remediation_enabled = each.value.remediation_enabled
    resources_clean_up  = each.value.resources_clean_up
  }

  template_or_rule {
    template_identifier = each.value.template_key == null ? null : try(aws_networksecuritymanager_template.this[each.value.template_key].arn, null)
    rule_identifier     = each.value.rule_key == null ? null : try(aws_networksecuritymanager_rule.this[each.value.rule_key].arn, null)
  }

  lifecycle {
    precondition {
      condition     = each.value.template_key == null || contains(keys(var.templates), coalesce(each.value.template_key, "none"))
      error_message = "Policy ${each.key} names template ${coalesce(each.value.template_key, "null")}, which is not a key of templates."
    }
    precondition {
      condition     = each.value.rule_key == null || contains(keys(var.rules), coalesce(each.value.rule_key, "none"))
      error_message = "Policy ${each.key} names rule ${coalesce(each.value.rule_key, "null")}, which is not a key of rules."
    }
  }
}
