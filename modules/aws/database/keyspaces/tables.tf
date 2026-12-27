resource "aws_keyspaces_table" "this" {
  for_each = var.tables

  keyspace_name        = var.create_keyspace ? aws_keyspaces_keyspace.this[0].name : local.keyspace_name
  table_name           = each.key
  default_time_to_live = try(each.value.ttl.default_seconds, null)
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  schema_definition {
    dynamic "column" {
      for_each = local.columns[each.key]

      content {
        name = column.key
        type = column.value
      }
    }

    dynamic "partition_key" {
      for_each = each.value.partition_key

      content {
        name = partition_key.value
      }
    }

    dynamic "clustering_key" {
      for_each = each.value.clustering_key

      content {
        name     = clustering_key.value.name
        order_by = clustering_key.value.order
      }
    }

    dynamic "static_column" {
      for_each = each.value.static_columns

      content {
        name = static_column.value
      }
    }
  }

  capacity_specification {
    throughput_mode      = each.value.capacity == null ? "PAY_PER_REQUEST" : "PROVISIONED"
    read_capacity_units  = try(each.value.capacity.read.min, null)
    write_capacity_units = try(each.value.capacity.write.min, null)
  }

  encryption_specification {
    type               = var.encryption == "customer_key" ? "CUSTOMER_MANAGED_KMS_KEY" : "AWS_OWNED_KMS_KEY"
    kms_key_identifier = var.kms_key_arn
  }

  point_in_time_recovery {
    status = each.value.point_in_time_recovery ? "ENABLED" : "DISABLED"
  }

  dynamic "ttl" {
    for_each = each.value.ttl == null ? [] : ["ENABLED"]

    content {
      status = ttl.value
    }
  }

  dynamic "client_side_timestamps" {
    for_each = each.value.client_side_timestamps || length(var.replica_regions) > 0 ? ["ENABLED"] : []

    content {
      status = client_side_timestamps.value
    }
  }

  lifecycle {
    ignore_changes = [capacity_specification, client_side_timestamps, schema_definition]

    postcondition {
      condition = (
        self.schema_definition[0].partition_key[*].name == each.value.partition_key &&
        [for key in self.schema_definition[0].clustering_key : "${key.name} ${key.order_by}"] == [for key in each.value.clustering_key : "${key.name} ${key.order}"] &&
        toset(self.schema_definition[0].static_column[*].name) == each.value.static_columns &&
        alltrue([for column in self.schema_definition[0].column : lookup(local.columns[each.key], column.name, "") == column.type])
      )
      error_message = "Table ${each.key} has other keys or static columns in AWS, or AWS has a column that is not in columns or has another type there. AWS cannot change this in a table: only a new, empty table can. Write the schema as it is in AWS: ${join(", ", [for column in self.schema_definition[0].column : "${column.name} ${column.type}"])}. Or add a table with a new name and copy the rows. Only if you do not need the rows, plan with -replace for this table."
    }

    postcondition {
      condition     = length(setsubtract(keys(local.columns[each.key]), self.schema_definition[0].column[*].name)) == 0
      error_message = "Table ${each.key} has new columns. Add them in AWS first, then apply again: aws keyspaces update-table --keyspace-name ${self.keyspace_name} --table-name ${each.key} --add-columns '${replace(replace(jsonencode([for name, type in local.columns[each.key] : { name = name, type = type } if !contains(self.schema_definition[0].column[*].name, name)]), "\\u003c", "<"), "\\u003e", ">")}'"
    }

    postcondition {
      condition     = try(self.client_side_timestamps[0].status, "DISABLED") == (each.value.client_side_timestamps || length(var.replica_regions) > 0 ? "ENABLED" : "DISABLED")
      error_message = each.value.client_side_timestamps || length(var.replica_regions) > 0 ? "Table ${each.key} has no client-side timestamps in AWS. Turn them on first, then apply again. AWS cannot turn them off again: aws keyspaces update-table --keyspace-name ${self.keyspace_name} --table-name ${each.key} --client-side-timestamps status=ENABLED" : "Table ${each.key} has client-side timestamps in AWS, and AWS cannot turn them off. Set client_side_timestamps = true, or the same replica_regions as the call that owns the keyspace."
    }

    postcondition {
      condition     = self.capacity_specification[0].throughput_mode == (each.value.capacity == null ? "PAY_PER_REQUEST" : "PROVISIONED")
      error_message = "Table ${each.key} is ${self.capacity_specification[0].throughput_mode} in AWS. Terraform cannot change this. Run this first, then apply again: aws keyspaces update-table --keyspace-name ${self.keyspace_name} --table-name ${each.key} --capacity-specification ${each.value.capacity == null ? "throughputMode=PAY_PER_REQUEST" : "throughputMode=PROVISIONED,readCapacityUnits=${each.value.capacity.read.min},writeCapacityUnits=${each.value.capacity.write.min}"}"
    }
  }

  depends_on = [data.aws_kms_key.this, aws_cloudcontrolapi_resource.type, aws_cloudcontrolapi_resource.outer_type]
}
