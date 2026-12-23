resource "aws_s3tables_table_bucket" "this" {
  count = local.create_bucket ? 1 : 0

  name          = local.rendered_name
  force_destroy = var.force_destroy
  tags          = local.tags

  encryption_configuration = {
    sse_algorithm = local.sse_algorithms[var.encryption]
    kms_key_arn   = var.kms_key_arn
  }

  maintenance_configuration = {
    iceberg_unreferenced_file_removal = {
      settings = {
        non_current_days  = local.unreferenced_file_removal.noncurrent_days
        unreferenced_days = local.unreferenced_file_removal.unreferenced_days
      }
      status = local.unreferenced_file_removal.enabled ? "enabled" : "disabled"
    }
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_s3tables_namespace" "this" {
  for_each = local.namespace_names

  namespace        = each.value
  table_bucket_arn = local.bucket_arn

  lifecycle {
    precondition {
      condition     = local.create_bucket ? true : split(":", var.existing_table_bucket.arn)[3] == data.aws_region.current.region && split(":", var.existing_table_bucket.arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "existing_table_bucket.arn must be in this account and Region. Terraform cannot manage tables across accounts: pass a provider of the account of the bucket."
    }
  }
}

resource "aws_s3tables_table" "this" {
  for_each = local.tables

  name             = each.value.name
  namespace        = contains(keys(local.namespace_names), each.value.namespace_key) ? aws_s3tables_namespace.this[each.value.namespace_key].namespace : each.value.namespace_key
  table_bucket_arn = local.bucket_arn
  format           = "ICEBERG"
  tags             = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })

  encryption_configuration = each.value.encryption == null ? null : {
    sse_algorithm = local.sse_algorithms[each.value.encryption]
    kms_key_arn   = each.value.kms_key_arn
  }

  maintenance_configuration = {
    iceberg_compaction = {
      settings = {
        target_file_size_mb = each.value.compaction.target_file_size_mb
      }
      status = each.value.compaction.enabled ? "enabled" : "disabled"
    }
    iceberg_snapshot_management = {
      settings = {
        max_snapshot_age_hours = each.value.snapshot_management.max_snapshot_age_hours
        min_snapshots_to_keep  = each.value.snapshot_management.min_snapshots_to_keep
      }
      status = each.value.snapshot_management.enabled ? "enabled" : "disabled"
    }
  }

  dynamic "metadata" {
    for_each = each.value.schema == null ? [] : [each.value]

    content {
      iceberg {
        properties = length(metadata.value.properties) > 0 ? metadata.value.properties : null

        schema {
          dynamic "field" {
            for_each = metadata.value.schema

            content {
              name     = field.value.name
              type     = field.value.type
              required = field.value.required
            }
          }
        }
      }
    }
  }

  lifecycle {
    ignore_changes = [metadata]

    precondition {
      condition     = local.create_bucket ? true : split(":", var.existing_table_bucket.arn)[3] == data.aws_region.current.region && split(":", var.existing_table_bucket.arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "existing_table_bucket.arn must be in this account and Region. Terraform cannot manage tables across accounts: pass a provider of the account of the bucket."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
