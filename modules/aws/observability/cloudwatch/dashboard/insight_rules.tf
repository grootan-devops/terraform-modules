resource "aws_cloudwatch_contributor_insight_rule" "this" {
  for_each = var.insight_rules

  rule_name       = "${local.rendered_name}-${each.key}"
  rule_state      = each.value.enabled ? "ENABLED" : "DISABLED"
  rule_definition = local.insight_rule_definitions[each.key]
  tags            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    precondition {
      condition     = length(local.insight_rule_definitions[each.key]) <= 8192
      error_message = "insight_rules[\"${each.key}\"] is ${length(local.insight_rule_definitions[each.key])} characters as JSON. AWS allows 8,192. Use fewer log groups, or a name that ends in *."
    }

    precondition {
      condition     = can(regex("^[ -~]+$", local.insight_rule_definitions[each.key]))
      error_message = "insight_rules[\"${each.key}\"] has characters that are not ASCII. AWS does not accept them in a rule."
    }
  }
}

resource "aws_cloudwatch_contributor_managed_insight_rule" "this" {
  for_each = local.managed_insight_rules

  resource_arn  = each.value.resource_arn
  template_name = each.value.template
  state         = each.value.enabled ? "ENABLED" : "DISABLED"
  tags          = merge(local.tags, { Name = "${local.rendered_name}-${each.value.key}" })
}
