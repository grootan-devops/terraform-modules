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
    type = each.value.update == null ? "EXTERNAL_INTEGRATION" : "FINDING_FIELDS_UPDATE"

    dynamic "finding_fields_update" {
      for_each = each.value.update[*]

      content {
        severity_id = finding_fields_update.value.severity_id
        status_id   = finding_fields_update.value.status_id
        comment     = finding_fields_update.value.comment
      }
    }

    dynamic "external_integration_configuration" {
      for_each = each.value.update == null ? [each.value.ticket_connector_arn] : []

      content {
        connector_arn = external_integration_configuration.value
      }
    }
  }

  depends_on = [aws_securityhub_aggregator_v2.this]
}
