resource "aws_backup_restore_testing_plan" "this" {
  for_each = var.restore_tests

  name                         = length("${local.underscored}_${each.key}") > 50 ? "${substr("${local.underscored}_${each.key}", 0, 44)}_${substr(md5("${local.underscored}_${each.key}"), 0, 5)}" : "${local.underscored}_${each.key}"
  schedule_expression          = local.crons["test/${each.key}"]
  schedule_expression_timezone = var.timezone
  start_window_hours           = 24
  tags                         = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  recovery_point_selection {
    algorithm             = "LATEST_WITHIN_WINDOW"
    include_vaults        = [local.vault_arn]
    recovery_point_types  = each.value.continuous ? ["CONTINUOUS", "SNAPSHOT"] : ["SNAPSHOT"]
    selection_window_days = each.value.from_last_days
  }
}

resource "aws_backup_restore_testing_selection" "this" {
  for_each = var.restore_tests

  name                       = length(each.key) > 50 ? "${substr(each.key, 0, 44)}_${substr(md5(each.key), 0, 5)}" : each.key
  restore_testing_plan_name  = aws_backup_restore_testing_plan.this[each.key].name
  iam_role_arn               = local.role_arn
  protected_resource_type    = each.value.resource_type
  protected_resource_arns    = length(each.value.tags) + length(each.value.except_tags) > 0 ? null : each.value.arns
  validation_window_hours    = each.value.keep_hours
  restore_metadata_overrides = length(each.value.settings) == 0 ? null : each.value.settings

  dynamic "protected_resource_conditions" {
    for_each = length(each.value.tags) + length(each.value.except_tags) > 0 ? [each.value] : []

    content {
      dynamic "string_equals" {
        for_each = protected_resource_conditions.value.tags

        content {
          key   = "aws:ResourceTag/${string_equals.key}"
          value = string_equals.value
        }
      }

      dynamic "string_not_equals" {
        for_each = protected_resource_conditions.value.except_tags

        content {
          key   = "aws:ResourceTag/${string_not_equals.key}"
          value = string_not_equals.value
        }
      }
    }
  }
}
