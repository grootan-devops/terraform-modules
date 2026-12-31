resource "aws_observabilityadmin_centralization_rule_for_organization" "this" {
  for_each = var.central_logs

  rule_name = "${local.rendered_name}-${each.key}"
  tags      = merge(var.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  rule {
    source {
      regions = each.value.from_regions
      scope   = local.central_scopes[each.key]

      source_logs_configuration {
        log_group_selection_criteria = each.value.log_groups
        encrypted_log_group_strategy = each.value.include_encrypted ? "ALLOW" : "SKIP"
      }

      dynamic "source_metrics_configuration" {
        for_each = each.value.metrics ? ["*"] : []

        content {
          metrics_selection_criteria = source_metrics_configuration.value
        }
      }
    }

    destination {
      account = coalesce(each.value.to_account_id, data.aws_caller_identity.current.account_id)
      region  = coalesce(each.value.to_region, data.aws_region.current.region)

      destination_logs_configuration {
        logs_encryption_configuration {
          encryption_strategy                     = each.value.encryption == "customer_key" ? "CUSTOMER_MANAGED" : "AWS_OWNED"
          kms_key_arn                             = each.value.kms_key_arn
          encryption_scope                        = each.value.encryption == "customer_key" ? "NEW_DESTINATION_LOG_GROUPS" : null
          encryption_conflict_resolution_strategy = each.value.encryption == "customer_key" ? "ALLOW" : null
        }

        dynamic "backup_configuration" {
          for_each = each.value.backup[*]

          content {
            region      = backup_configuration.value.region
            kms_key_arn = backup_configuration.value.kms_key_arn
          }
        }

        dynamic "log_group_name_configuration" {
          for_each = each.value.log_group_name[*]

          content {
            log_group_name_pattern = log_group_name_configuration.value
          }
        }
      }

      dynamic "destination_metrics_configuration" {
        for_each = each.value.metrics ? [each.value.backup] : []

        content {
          dynamic "backup_configuration" {
            for_each = destination_metrics_configuration.value[*]

            content {
              region = backup_configuration.value.region
            }
          }
        }
      }
    }
  }
}
