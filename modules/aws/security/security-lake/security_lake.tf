resource "aws_securitylake_data_lake" "this" {
  meta_store_manager_role_arn = local.role_arns.metastore
  tags                        = local.tags

  configuration {
    region                   = local.main_region
    encryption_configuration = [{ kms_key_id = local.kms_key_ids[local.main_region] }]

    dynamic "lifecycle_configuration" {
      for_each = local.lifecycles[local.main_region]

      content {
        dynamic "transition" {
          for_each = lifecycle_configuration.value.move_after_days

          content {
            storage_class = transition.key
            days          = transition.value
          }
        }

        dynamic "expiration" {
          for_each = lifecycle_configuration.value.delete_after_days == 0 ? [] : [lifecycle_configuration.value.delete_after_days]

          content {
            days = expiration.value
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !contains(keys(var.other_regions), local.main_region)
      error_message = "other_regions must not have ${local.main_region}: that is the main Region, the one of the provider."
    }
  }

  depends_on = [data.aws_kms_key.this, module.metastore_role]
}

resource "aws_securitylake_data_lake" "other" {
  for_each = var.other_regions

  meta_store_manager_role_arn = local.role_arns.metastore
  tags                        = local.tags

  configuration {
    region                   = each.key
    encryption_configuration = [{ kms_key_id = local.kms_key_ids[each.key] }]

    dynamic "lifecycle_configuration" {
      for_each = local.lifecycles[each.key]

      content {
        dynamic "transition" {
          for_each = lifecycle_configuration.value.move_after_days

          content {
            storage_class = transition.key
            days          = transition.value
          }
        }

        dynamic "expiration" {
          for_each = lifecycle_configuration.value.delete_after_days == 0 ? [] : [lifecycle_configuration.value.delete_after_days]

          content {
            days = expiration.value
          }
        }
      }
    }

    dynamic "replication_configuration" {
      for_each = each.value.copy_to_main_region ? [local.main_region] : []

      content {
        regions  = [replication_configuration.value]
        role_arn = local.role_arns.replication
      }
    }
  }

  depends_on = [aws_securitylake_data_lake.this, module.replication_role]
}
