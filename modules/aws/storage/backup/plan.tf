resource "aws_backup_plan" "this" {
  for_each = var.plan.create ? toset(["this"]) : toset([])

  name = local.backup_name

  dynamic "rule" {
    for_each = var.plan.rules

    content {
      rule_name                    = rule.key
      target_vault_name            = local.vault_name
      schedule                     = rule.value.schedule
      schedule_expression_timezone = rule.value.schedule_timezone
      start_window                 = rule.value.start_window
      completion_window            = rule.value.completion_window
      enable_continuous_backup     = rule.value.enable_continuous_backup
      recovery_point_tags          = merge(var.plan.recovery_point_tags, rule.value.recovery_point_tags, local.governance_tags)

      lifecycle {
        delete_after                              = rule.value.lifecycle.delete_after
        cold_storage_after                        = rule.value.lifecycle.cold_storage_after
        opt_in_to_archive_for_supported_resources = rule.value.lifecycle.opt_in_to_archive
      }

      dynamic "copy_action" {
        for_each = rule.value.copy_actions

        content {
          destination_vault_arn = copy_action.value.destination_vault_arn

          lifecycle {
            delete_after                              = copy_action.value.lifecycle.delete_after
            cold_storage_after                        = copy_action.value.lifecycle.cold_storage_after
            opt_in_to_archive_for_supported_resources = copy_action.value.lifecycle.opt_in_to_archive
          }
        }
      }
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition = alltrue([
        for arn in values(local.copy_destinations) :
        split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id
      ])
      error_message = "plan copy_actions destinations ${jsonencode([for arn in values(local.copy_destinations) : arn if !(split(":", arn)[1] == data.aws_partition.current.partition && split(":", arn)[4] == data.aws_caller_identity.current.account_id)])} are outside the caller's partition or account ${data.aws_caller_identity.current.account_id}. Allowed: destination vaults in this account (cross-account copy needs AWS Organizations and a destination vault policy, which this module does not manage)."
    }
  }
}
