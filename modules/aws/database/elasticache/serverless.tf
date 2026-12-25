resource "aws_elasticache_serverless_cache" "this" {
  count = local.serverless ? 1 : 0

  name                     = local.cluster_name
  description              = local.description
  engine                   = var.engine
  major_engine_version     = var.engine_version
  connection_type          = var.public_access ? "public" : "vpc"
  network_type             = var.network_type
  subnet_ids               = var.public_access ? null : var.subnet_ids
  security_group_ids       = var.public_access ? null : var.security_group_ids
  kms_key_id               = var.kms_key_arn
  user_group_id            = local.create_user_group ? aws_elasticache_user_group.this[0].user_group_id : var.user_group_id
  snapshot_retention_limit = coalesce(var.backup_retention_days, 1)
  daily_snapshot_time      = var.backup_window
  snapshot_arns_to_restore = try(var.restore.snapshot_arns, null)
  tags                     = local.tags

  dynamic "cache_usage_limits" {
    for_each = var.usage_limits == null ? [] : [var.usage_limits]

    content {
      dynamic "data_storage" {
        for_each = cache_usage_limits.value.storage_gb == null ? [] : [cache_usage_limits.value.storage_gb]

        content {
          minimum = data_storage.value.min
          maximum = data_storage.value.max
          unit    = "GB"
        }
      }

      dynamic "ecpu_per_second" {
        for_each = cache_usage_limits.value.ecpu_per_second == null ? [] : [cache_usage_limits.value.ecpu_per_second]

        content {
          minimum = ecpu_per_second.value.min
          maximum = ecpu_per_second.value.max
        }
      }
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [connection_type, kms_key_id, name, network_type, snapshot_arns_to_restore, subnet_ids]

    postcondition {
      condition     = self.name == local.cluster_name
      error_message = "The cache is ${self.name} in AWS, but the inputs give ${local.cluster_name}. Another name needs a new, empty cache. Set cluster_name = \"${self.name}\" to keep this one."
    }

    postcondition {
      condition     = coalesce(self.kms_key_id, "none") == coalesce(var.kms_key_arn, "none")
      error_message = "The cache uses the key ${coalesce(self.kms_key_id, "of AWS")}, but the inputs give ${coalesce(var.kms_key_arn, "the key of AWS")}. AWS cannot change it. Set it as it was, or make a second cache with another name from a backup."
    }

    postcondition {
      condition     = self.network_type == var.network_type && self.connection_type == (var.public_access ? "public" : "vpc") && (var.public_access || toset(self.subnet_ids) == toset(var.subnet_ids))
      error_message = "AWS cannot change network_type, public_access or subnet_ids of a cache. It has network_type ${self.network_type}, connection ${self.connection_type} and the subnets ${jsonencode(self.subnet_ids)}. Set them as they were, or make a second cache with another name from a backup."
    }

    precondition {
      condition     = alltrue([for user in values(local.password_users) : split(":", user.secret_arn)[3] == data.aws_region.current.region])
      error_message = "users[*].password.secret_arn must be a secret of the Region ${data.aws_region.current.region}, like the cache."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
