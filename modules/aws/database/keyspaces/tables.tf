resource "aws_keyspaces_table" "this" {
  for_each = var.tables

  keyspace_name        = aws_keyspaces_keyspace.this.name
  table_name           = each.key
  default_time_to_live = each.value.ttl.default_seconds

  schema_definition {
    dynamic "column" {
      for_each = each.value.columns

      content {
        name = column.key
        type = column.value
      }
    }

    dynamic "partition_key" {
      for_each = each.value.partition_keys

      content {
        name = partition_key.value
      }
    }

    dynamic "clustering_key" {
      for_each = each.value.clustering_keys

      content {
        name     = clustering_key.value.name
        order_by = clustering_key.value.order_by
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
    throughput_mode = "PAY_PER_REQUEST"
  }

  # The key ARN read back by the inline key check, so the table waits for the check.
  encryption_specification {
    type               = "CUSTOMER_MANAGED_KMS_KEY"
    kms_key_identifier = data.aws_kms_key.this.arn
  }

  point_in_time_recovery {
    status = "ENABLED"
  }

  dynamic "comment" {
    for_each = each.value.comment == null ? [] : [each.value.comment]

    content {
      message = comment.value
    }
  }

  dynamic "ttl" {
    for_each = each.value.ttl.custom_enabled ? ["ENABLED"] : []

    content {
      status = ttl.value
    }
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
