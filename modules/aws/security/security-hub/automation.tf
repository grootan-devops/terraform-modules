resource "aws_securityhub_automation_rule_v2" "this" {
  for_each = var.automation_rules

  rule_name   = "${local.rendered_name}-${each.key}"
  description = each.value.description
  rule_order  = each.value.order
  rule_status = each.value.enabled ? "ENABLED" : "DISABLED"
  tags        = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  criteria {
    ocsf_finding_criteria_json = each.value.criteria_json
  }

  action {
    type = "FINDING_FIELDS_UPDATE"

    finding_fields_update {
      severity_id = each.value.update.severity_id
      status_id   = each.value.update.status_id
      comment     = each.value.update.comment
    }
  }

  depends_on = [aws_securityhub_aggregator_v2.this]
}
