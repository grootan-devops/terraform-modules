resource "aws_s3tables_table" "this" {
  name             = var.name
  namespace        = var.namespace
  table_bucket_arn = var.table_bucket_arn
  format           = "ICEBERG"

  # Set only for a per-table key. The provider replaces the table when this value changes.
  encryption_configuration = local.encryption_configuration

  # Optional and Computed in the provider. The module always sets it, so a change made outside
  # Terraform is reverted on the next apply.
  maintenance_configuration = {
    iceberg_compaction = {
      status = var.maintenance.compaction.status
      settings = {
        target_file_size_mb = var.maintenance.compaction.target_file_size_mb
      }
    }
    iceberg_snapshot_management = {
      status = var.maintenance.snapshot_management.status
      settings = {
        min_snapshots_to_keep  = var.maintenance.snapshot_management.min_snapshots_to_keep
        max_snapshot_age_hours = var.maintenance.snapshot_management.max_snapshot_age_hours
      }
    }
  }

  dynamic "metadata" {
    for_each = length(var.iceberg.fields) > 0 ? [var.iceberg] : []

    content {
      iceberg {
        properties = length(metadata.value.properties) > 0 ? metadata.value.properties : null

        schema {
          dynamic "field" {
            for_each = metadata.value.fields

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

  tags = local.tags
}
