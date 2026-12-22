resource "aws_dynamodb_table" "this" {
  name                        = local.rendered_name
  billing_mode                = local.billing_mode
  hash_key                    = var.key.hash.name
  range_key                   = var.key.range == null ? null : var.key.range.name
  read_capacity               = local.provisioned ? var.capacity.read_units : null
  write_capacity              = local.provisioned ? var.capacity.write_units : null
  table_class                 = var.table.table_class
  deletion_protection_enabled = var.table.deletion_protection
  stream_enabled              = var.stream.enabled
  stream_view_type            = var.stream.enabled ? var.stream.view_type : null

  dynamic "attribute" {
    for_each = local.attributes

    content {
      name = attribute.key
      type = attribute.value
    }
  }

  # key_schema only; the inline hash_key and range_key of an index are deprecated in the provider.
  dynamic "global_secondary_index" {
    for_each = var.global_secondary_indexes

    content {
      name               = global_secondary_index.key
      projection_type    = global_secondary_index.value.projection_type
      non_key_attributes = global_secondary_index.value.projection_type == "INCLUDE" ? global_secondary_index.value.non_key_attributes : null
      read_capacity      = local.provisioned ? global_secondary_index.value.read_units : null
      write_capacity     = local.provisioned ? global_secondary_index.value.write_units : null

      dynamic "key_schema" {
        for_each = concat(
          [for attr in global_secondary_index.value.hash_keys : { name = attr.name, key_type = "HASH" }],
          [for attr in global_secondary_index.value.range_keys : { name = attr.name, key_type = "RANGE" }],
        )

        content {
          attribute_name = key_schema.value.name
          key_type       = key_schema.value.key_type
        }
      }

      dynamic "on_demand_throughput" {
        for_each = !local.provisioned && (global_secondary_index.value.on_demand_max_read_units != null || global_secondary_index.value.on_demand_max_write_units != null) ? [global_secondary_index.value] : []

        content {
          max_read_request_units  = on_demand_throughput.value.on_demand_max_read_units
          max_write_request_units = on_demand_throughput.value.on_demand_max_write_units
        }
      }
    }
  }

  dynamic "local_secondary_index" {
    for_each = var.local_secondary_indexes

    content {
      name               = local_secondary_index.key
      range_key          = local_secondary_index.value.range_key.name
      projection_type    = local_secondary_index.value.projection_type
      non_key_attributes = local_secondary_index.value.projection_type == "INCLUDE" ? local_secondary_index.value.non_key_attributes : null
    }
  }

  dynamic "on_demand_throughput" {
    for_each = !local.provisioned && (var.capacity.on_demand_max_read_units != null || var.capacity.on_demand_max_write_units != null) ? [var.capacity] : []

    content {
      max_read_request_units  = on_demand_throughput.value.on_demand_max_read_units
      max_write_request_units = on_demand_throughput.value.on_demand_max_write_units
    }
  }

  dynamic "warm_throughput" {
    for_each = var.capacity.warm_read_units != null || var.capacity.warm_write_units != null ? [var.capacity] : []

    content {
      read_units_per_second  = warm_throughput.value.warm_read_units
      write_units_per_second = warm_throughput.value.warm_write_units
    }
  }

  # Always written: ttl is Optional and Computed, so removing the block would leave TTL on.
  ttl {
    enabled        = var.ttl.attribute_name != null && var.ttl.enabled
    attribute_name = var.ttl.attribute_name
  }

  point_in_time_recovery {
    enabled                 = true
    recovery_period_in_days = var.table.pitr_recovery_days
  }

  # Both arguments always set: enabled = false would select the AWS owned key and a null ARN the
  # aws/dynamodb managed key.
  server_side_encryption {
    enabled     = true
    kms_key_arn = data.aws_kms_key.this.arn
  }

  # Global table replicas (version 2019.11.21), managed by this table through UpdateTable in its own
  # Region. propagate_tags is fixed: AWS does not copy tags to replicas, and the governance tags
  # must reach every replica. Multi-Region strong consistency is not offered.
  dynamic "replica" {
    for_each = var.replicas

    content {
      region_name                 = replica.key
      kms_key_arn                 = data.aws_kms_key.replica[replica.key].arn
      deletion_protection_enabled = replica.value.deletion_protection
      point_in_time_recovery      = replica.value.point_in_time_recovery
      propagate_tags              = true
      consistency_mode            = "EVENTUAL"
    }
  }

  tags = local.tags

  lifecycle {
    postcondition {
      condition     = self.arn == local.table_arn
      error_message = "Table ARN ${self.arn} differs from ${local.table_arn}, the ARN the resource policy and index_arns are built from."
    }
  }
}
