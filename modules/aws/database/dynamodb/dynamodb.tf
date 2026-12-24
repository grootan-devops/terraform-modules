#trivy:ignore:AWS-0025
resource "aws_dynamodb_table" "this" {
  name                        = local.table_name
  billing_mode                = local.provisioned ? "PROVISIONED" : "PAY_PER_REQUEST"
  hash_key                    = var.partition_key.name
  range_key                   = try(var.sort_key.name, null)
  read_capacity               = local.provisioned ? var.capacity.read.min : null
  write_capacity              = local.provisioned ? var.capacity.write.min : null
  table_class                 = var.table_class
  deletion_protection_enabled = var.deletion_protection
  stream_enabled              = local.stream_view_type != null
  stream_view_type            = local.stream_view_type
  restore_source_table_arn    = try(var.restore.table_arn, null)
  restore_backup_arn          = try(var.restore.backup_arn, null)
  restore_date_time           = try(var.restore.date_time, null)
  restore_to_latest_time      = try(var.restore.table_arn, null) != null && try(var.restore.date_time, null) == null ? true : null
  tags                        = local.tags

  dynamic "attribute" {
    for_each = local.key_attributes

    content {
      name = attribute.key
      type = attribute.value
    }
  }

  dynamic "global_secondary_index" {
    for_each = var.global_indexes

    content {
      name               = global_secondary_index.key
      projection_type    = local.projections[global_secondary_index.key]
      non_key_attributes = local.projections[global_secondary_index.key] == "INCLUDE" ? global_secondary_index.value.attributes : null
      read_capacity      = global_secondary_index.value.read_units
      write_capacity     = global_secondary_index.value.write_units

      dynamic "key_schema" {
        for_each = concat(
          [for key in global_secondary_index.value.partition_keys : { name = key.name, type = "HASH" }],
          [for key in global_secondary_index.value.sort_keys : { name = key.name, type = "RANGE" }],
        )

        content {
          attribute_name = key_schema.value.name
          key_type       = key_schema.value.type
        }
      }

      dynamic "on_demand_throughput" {
        for_each = global_secondary_index.value.max_read_units == null && global_secondary_index.value.max_write_units == null ? [] : [global_secondary_index.value]

        content {
          max_read_request_units  = on_demand_throughput.value.max_read_units
          max_write_request_units = on_demand_throughput.value.max_write_units
        }
      }

    }
  }

  dynamic "local_secondary_index" {
    for_each = var.local_indexes

    content {
      name               = local_secondary_index.key
      range_key          = local_secondary_index.value.sort_key.name
      projection_type    = local.projections[local_secondary_index.key]
      non_key_attributes = local.projections[local_secondary_index.key] == "INCLUDE" ? sort(local_secondary_index.value.attributes) : null
    }
  }

  dynamic "on_demand_throughput" {
    for_each = var.capacity.max_read_units == null && var.capacity.max_write_units == null ? [] : [var.capacity]

    content {
      max_read_request_units  = on_demand_throughput.value.max_read_units
      max_write_request_units = on_demand_throughput.value.max_write_units
    }
  }


  ttl {
    enabled        = try(var.ttl.enabled, false)
    attribute_name = try(var.ttl.attribute_name, null)
  }

  point_in_time_recovery {
    enabled                 = var.point_in_time_recovery.enabled
    recovery_period_in_days = var.point_in_time_recovery.enabled ? var.point_in_time_recovery.days : null
  }

  server_side_encryption {
    enabled     = var.encryption == "customer_key"
    kms_key_arn = var.kms_key_arn
  }

  dynamic "replica" {
    for_each = var.replicas

    content {
      region_name                 = replica.key
      kms_key_arn                 = replica.value.kms_key_arn
      deletion_protection_enabled = replica.value.deletion_protection
      point_in_time_recovery      = replica.value.point_in_time_recovery
      consistency_mode            = var.strong_consistency == null ? "EVENTUAL" : "STRONG"
      propagate_tags              = true
    }
  }

  dynamic "global_table_witness" {
    for_each = try(var.strong_consistency.witness_region, null) == null ? [] : [var.strong_consistency.witness_region]

    content {
      region_name = global_table_witness.value
    }
  }

  dynamic "import_table" {
    for_each = var.import_from_s3 == null ? [] : [var.import_from_s3]

    content {
      input_format           = import_table.value.format
      input_compression_type = import_table.value.compression

      dynamic "input_format_options" {
        for_each = import_table.value.format == "CSV" ? [import_table.value.csv_delimiter] : []

        content {
          csv {
            delimiter = input_format_options.value
          }
        }
      }

      s3_bucket_source {
        bucket       = import_table.value.bucket
        bucket_owner = import_table.value.bucket_owner
        key_prefix   = import_table.value.key_prefix
      }
    }
  }

  timeouts {
    create = "10h"
    update = "10h"
    delete = "1h"
  }

  lifecycle {
    ignore_changes = [
      name,
      hash_key,
      range_key,
      local_secondary_index,
      read_capacity,
      write_capacity,
      import_table,
      restore_backup_arn,
      restore_date_time,
      restore_source_table_arn,
      restore_to_latest_time,
    ]

    precondition {
      condition     = !contains(concat(keys(var.replicas), [try(coalesce(var.strong_consistency.witness_region), "")]), data.aws_region.current.region)
      error_message = "replicas and strong_consistency.witness_region must be other Regions than ${data.aws_region.current.region}, where the table is created."
    }

    postcondition {
      condition     = self.name == local.table_name
      error_message = "The table is ${self.name} in AWS, but the inputs give ${local.table_name}. Another name needs a new, empty table. Set table_name = \"${self.name}\" to keep this one."
    }

    postcondition {
      condition     = self.hash_key == var.partition_key.name && try(coalesce(self.range_key), "") == try(var.sort_key.name, "")
      error_message = "The table has the partition key ${self.hash_key} and ${try("the sort key ${coalesce(self.range_key)}", "no sort key")} in AWS. AWS cannot change them. Write them as they are, or make a new table with another name and copy the items."
    }

    postcondition {
      condition = {
        for index in self.local_secondary_index : index.name => [index.range_key, index.projection_type, join(",", sort(coalesce(index.non_key_attributes, [])))]
        } == {
        for name, index in var.local_indexes : name => [index.sort_key.name, local.projections[name], join(",", sort(coalesce(index.attributes, [])))]
      }
      error_message = "The table has other local indexes than local_indexes. AWS can only make them together with a new table. Write them as they are, use global_indexes, or make a new table with another name and copy the items."
    }

    postcondition {
      condition     = { for key in self.attribute : key.name => key.type } == local.key_attributes
      error_message = "AWS has the key attributes ${join(", ", [for key in self.attribute : "${key.name} (${key.type})"])}, but the inputs give ${join(", ", [for name, type in local.key_attributes : "${name} (${type})"])}. The type of a key cannot change: use a new table, or a new index with another attribute. If you removed the last global index, the provider does not delete it: run aws dynamodb update-table --table-name ${self.name} --global-secondary-index-updates '[{\"Delete\":{\"IndexName\":\"<name>\"}}]' and plan again."
    }
  }

  depends_on = [data.aws_kms_key.this]
}
