resource "aws_backup_selection" "this" {
  for_each = var.plan.create ? var.selections : {}

  name          = each.key
  plan_id       = aws_backup_plan.this["this"].id
  iam_role_arn  = local.role_arn
  resources     = each.value.resources
  not_resources = each.value.not_resources

  dynamic "condition" {
    for_each = length(concat(each.value.conditions.string_equals, each.value.conditions.string_like, each.value.conditions.string_not_equals, each.value.conditions.string_not_like)) > 0 ? [each.value.conditions] : []

    content {
      dynamic "string_equals" {
        for_each = condition.value.string_equals

        content {
          key   = string_equals.value.key
          value = string_equals.value.value
        }
      }

      dynamic "string_like" {
        for_each = condition.value.string_like

        content {
          key   = string_like.value.key
          value = string_like.value.value
        }
      }

      dynamic "string_not_equals" {
        for_each = condition.value.string_not_equals

        content {
          key   = string_not_equals.value.key
          value = string_not_equals.value.value
        }
      }

      dynamic "string_not_like" {
        for_each = condition.value.string_not_like

        content {
          key   = string_not_like.value.key
          value = string_not_like.value.value
        }
      }
    }
  }

  # The role's policies must be attached before AWS Backup validates the role on the selection.
  depends_on = [module.role]
}
