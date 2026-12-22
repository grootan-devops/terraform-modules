resource "aws_inspector2_filter" "this" {
  for_each = var.filters

  name        = local.filter_names[each.key]
  action      = each.value.action
  description = each.value.description
  reason      = each.value.reason

  filter_criteria {
    dynamic "aws_account_id" {
      for_each = each.value.criteria.aws_account_id

      content {
        comparison = aws_account_id.value.comparison
        value      = aws_account_id.value.value
      }
    }

    dynamic "resource_id" {
      for_each = each.value.criteria.resource_id

      content {
        comparison = resource_id.value.comparison
        value      = resource_id.value.value
      }
    }

    dynamic "resource_type" {
      for_each = each.value.criteria.resource_type

      content {
        comparison = resource_type.value.comparison
        value      = resource_type.value.value
      }
    }

    dynamic "severity" {
      for_each = each.value.criteria.severity

      content {
        comparison = severity.value.comparison
        value      = severity.value.value
      }
    }

    dynamic "finding_status" {
      for_each = each.value.criteria.finding_status

      content {
        comparison = finding_status.value.comparison
        value      = finding_status.value.value
      }
    }

    dynamic "finding_type" {
      for_each = each.value.criteria.finding_type

      content {
        comparison = finding_type.value.comparison
        value      = finding_type.value.value
      }
    }

    dynamic "vulnerability_id" {
      for_each = each.value.criteria.vulnerability_id

      content {
        comparison = vulnerability_id.value.comparison
        value      = vulnerability_id.value.value
      }
    }

    dynamic "title" {
      for_each = each.value.criteria.title

      content {
        comparison = title.value.comparison
        value      = title.value.value
      }
    }

    dynamic "component_id" {
      for_each = each.value.criteria.component_id

      content {
        comparison = component_id.value.comparison
        value      = component_id.value.value
      }
    }
  }

  tags = local.filter_tags[each.key]

  # Deactivating Inspector deletes the account's filters, so a filter is created after scanning is
  # enabled and removed before it is disabled.
  depends_on = [aws_inspector2_enabler.this]
}
