resource "aws_backup_restore_testing_plan" "this" {
  for_each = var.restore_testing.create ? toset(["this"]) : toset([])

  name                         = local.restore_testing_plan_name
  schedule_expression          = var.restore_testing.schedule
  schedule_expression_timezone = var.restore_testing.timezone
  start_window_hours           = var.restore_testing.start_window_hours

  recovery_point_selection {
    algorithm             = var.restore_testing.algorithm
    include_vaults        = coalesce(var.restore_testing.include_vaults, toset([local.vault_arn]))
    exclude_vaults        = var.restore_testing.exclude_vaults
    recovery_point_types  = var.restore_testing.recovery_point_types
    selection_window_days = var.restore_testing.selection_window_days
  }

  tags = local.tags
}

resource "aws_backup_restore_testing_selection" "this" {
  for_each = var.restore_testing.create ? var.restore_testing.selections : {}

  name                       = each.key
  restore_testing_plan_name  = aws_backup_restore_testing_plan.this["this"].name
  iam_role_arn               = local.role_arn
  protected_resource_type    = each.value.protected_resource_type
  validation_window_hours    = each.value.validation_window_hours
  restore_metadata_overrides = length(each.value.restore_metadata_overrides) > 0 ? each.value.restore_metadata_overrides : null

  # The provider takes exactly one of the ARN list or the conditions; ["*"] with conditions
  # (the input shape) is sent as the conditions alone.
  protected_resource_arns = length(concat(each.value.conditions.string_equals, each.value.conditions.string_not_equals)) > 0 ? null : each.value.protected_resource_arns

  dynamic "protected_resource_conditions" {
    for_each = length(concat(each.value.conditions.string_equals, each.value.conditions.string_not_equals)) > 0 ? [each.value.conditions] : []

    content {
      dynamic "string_equals" {
        for_each = protected_resource_conditions.value.string_equals

        content {
          key   = string_equals.value.key
          value = string_equals.value.value
        }
      }

      dynamic "string_not_equals" {
        for_each = protected_resource_conditions.value.string_not_equals

        content {
          key   = string_not_equals.value.key
          value = string_not_equals.value.value
        }
      }
    }
  }

  # The restore policy must be attached before AWS Backup validates the role on the selection.
  depends_on = [module.role]
}
