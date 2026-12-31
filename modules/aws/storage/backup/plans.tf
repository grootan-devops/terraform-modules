resource "aws_backup_plan" "this" {
  for_each = var.plans

  name = local.plan_names[each.key]
  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  dynamic "rule" {
    for_each = each.value.schedules

    content {
      rule_name                    = rule.key
      target_vault_name            = local.vault_name
      schedule                     = local.crons["${each.key}/${rule.key}"]
      schedule_expression_timezone = var.timezone
      start_window                 = rule.value.start_within_minutes
      completion_window            = rule.value.finish_within_minutes
      enable_continuous_backup     = rule.value.continuous == null ? local.continuous_schedules[each.key] == rule.key : rule.value.continuous
      recovery_point_tags          = merge(rule.value.tags, local.governance_tags)

      lifecycle {
        delete_after                              = rule.value.keep_days
        cold_storage_after                        = rule.value.cold_after_days
        opt_in_to_archive_for_supported_resources = rule.value.cold_after_days == null ? null : true
      }

      dynamic "copy_action" {
        for_each = rule.value.copy_to

        content {
          destination_vault_arn = copy_action.value.vault_arn

          lifecycle {
            delete_after       = copy_action.value.keep_days == null ? rule.value.keep_days : copy_action.value.keep_days
            cold_storage_after = copy_action.value.cold_after_days
          }
        }
      }

      # A copy, and not the other target of the rule: AWS would then keep only the backup in the air-gapped vault, where no restore test looks.
      dynamic "copy_action" {
        for_each = rule.value.air_gapped ? aws_backup_logically_air_gapped_vault.this[*].arn : []

        content {
          destination_vault_arn = copy_action.value

          lifecycle {
            delete_after = rule.value.keep_days
          }
        }
      }

      dynamic "scan_action" {
        for_each = var.malware_scan[*]

        content {
          malware_scanner = "GUARDDUTY"
          scan_mode       = scan_action.value.full ? "FULL_SCAN" : "INCREMENTAL_SCAN"
        }
      }
    }
  }

  dynamic "advanced_backup_setting" {
    for_each = var.windows_vss ? [true] : []

    content {
      resource_type  = "EC2"
      backup_options = { WindowsVSS = "enabled" }
    }
  }

  dynamic "scan_setting" {
    for_each = var.malware_scan[*]

    content {
      malware_scanner  = "GUARDDUTY"
      resource_types   = scan_setting.value.resource_types
      scanner_role_arn = scan_setting.value.scanner_role_arn
    }
  }

  depends_on = [aws_backup_vault_lock_configuration.this]
}

resource "aws_backup_selection" "this" {
  for_each = local.selections

  name          = length(each.key) > 50 ? "${substr(each.key, 0, 44)}-${substr(md5(each.key), 0, 5)}" : each.key
  plan_id       = aws_backup_plan.this[each.value.plan].id
  iam_role_arn  = local.role_arn
  resources     = each.value.arns
  not_resources = each.value.except

  dynamic "condition" {
    for_each = length(each.value.tags) + length(each.value.tags_like) + length(each.value.except_tags) + length(each.value.except_tags_like) > 0 ? [each.value] : []

    content {
      dynamic "string_equals" {
        for_each = condition.value.tags

        content {
          key   = "aws:ResourceTag/${string_equals.key}"
          value = string_equals.value
        }
      }

      dynamic "string_like" {
        for_each = condition.value.tags_like

        content {
          key   = "aws:ResourceTag/${string_like.key}"
          value = string_like.value
        }
      }

      dynamic "string_not_equals" {
        for_each = condition.value.except_tags

        content {
          key   = "aws:ResourceTag/${string_not_equals.key}"
          value = string_not_equals.value
        }
      }

      dynamic "string_not_like" {
        for_each = condition.value.except_tags_like

        content {
          key   = "aws:ResourceTag/${string_not_like.key}"
          value = string_not_like.value
        }
      }
    }
  }

  depends_on = [module.role]
}
