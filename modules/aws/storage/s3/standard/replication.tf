module "replication_role" {
  source = "../../../security/iam/role"
  count  = length(var.replication) > 0 && var.replication_role.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-s3-replication-${terraform_data.region.output}"
  description              = "Lets S3 copy files from the bucket ${aws_s3_bucket.this.bucket}."
  tags                     = var.tags
  trusted_services         = ["s3.amazonaws.com"]
  managed_policy_arns      = var.replication_role.managed_policy_arns
  permissions_boundary_arn = var.replication_role.permissions_boundary_arn

  inline_policies = {
    replicate = { statements = local.replication_statements }
  }
}

resource "aws_s3_bucket_replication_configuration" "this" {
  count = length(var.replication) > 0 ? 1 : 0

  bucket = aws_s3_bucket.this.id
  role   = var.replication_role.role == null ? module.replication_role[0].arn : var.replication_role.role.arn

  dynamic "rule" {
    for_each = var.replication

    content {
      id       = rule.key
      status   = rule.value.enabled ? "Enabled" : "Disabled"
      priority = local.replication_priorities[rule.key]

      filter {
        prefix = length(rule.value.tags) == 0 ? rule.value.prefix : null

        dynamic "tag" {
          for_each = length(rule.value.tags) == 1 && rule.value.prefix == null ? rule.value.tags : {}

          content {
            key   = tag.key
            value = tag.value
          }
        }

        dynamic "and" {
          for_each = length(rule.value.tags) > 1 || (length(rule.value.tags) == 1 && rule.value.prefix != null) ? [rule.value] : []

          content {
            prefix = and.value.prefix
            tags   = and.value.tags
          }
        }
      }

      delete_marker_replication {
        status = rule.value.delete_markers ? "Enabled" : "Disabled"
      }

      dynamic "source_selection_criteria" {
        for_each = var.encryption == "customer_key" || rule.value.two_way ? [rule.value] : []

        content {
          dynamic "sse_kms_encrypted_objects" {
            for_each = var.encryption == "customer_key" ? ["Enabled"] : []

            content {
              status = sse_kms_encrypted_objects.value
            }
          }

          dynamic "replica_modifications" {
            for_each = source_selection_criteria.value.two_way ? ["Enabled"] : []

            content {
              status = replica_modifications.value
            }
          }
        }
      }

      destination {
        bucket        = rule.value.bucket_arn
        account       = rule.value.account_id
        storage_class = rule.value.storage_class

        dynamic "access_control_translation" {
          for_each = rule.value.account_id == null ? [] : ["Destination"]

          content {
            owner = access_control_translation.value
          }
        }

        dynamic "encryption_configuration" {
          for_each = var.encryption == "customer_key" ? [rule.value.kms_key_arn] : []

          content {
            replica_kms_key_id = encryption_configuration.value
          }
        }

        dynamic "metrics" {
          for_each = rule.value.metrics || rule.value.time_control ? [rule.value] : []

          content {
            status = "Enabled"

            dynamic "event_threshold" {
              for_each = metrics.value.time_control ? [15] : []

              content {
                minutes = event_threshold.value
              }
            }
          }
        }

        dynamic "replication_time" {
          for_each = rule.value.time_control ? [15] : []

          content {
            status = "Enabled"

            time {
              minutes = replication_time.value
            }
          }
        }
      }
    }
  }

  depends_on = [module.replication_role, aws_s3_bucket_policy.this, aws_s3_bucket_object_lock_configuration.this]
}
