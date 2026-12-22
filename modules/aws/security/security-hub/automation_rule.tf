resource "aws_securityhub_automation_rule_v2" "this" {
  for_each = var.automation_rules

  rule_name   = each.key
  description = coalesce(each.value.description, "Security Hub automation rule ${each.key} managed by ${local.rendered_name}")
  rule_order  = each.value.rule_order
  rule_status = each.value.rule_status

  criteria {
    ocsf_finding_criteria_json = each.value.criteria.ocsf_finding_criteria_json
  }

  action {
    type = each.value.action.type

    dynamic "finding_fields_update" {
      for_each = each.value.action.finding_fields_update == null ? [] : [each.value.action.finding_fields_update]

      content {
        comment     = finding_fields_update.value.comment
        severity_id = finding_fields_update.value.severity_id
        status_id   = finding_fields_update.value.status_id
      }
    }

    dynamic "external_integration_configuration" {
      for_each = each.value.action.external_integration_configuration == null ? [] : [each.value.action.external_integration_configuration]

      content {
        connector_arn = external_integration_configuration.value.connector_arn
      }
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_securityhub_account_v2.this]
}
