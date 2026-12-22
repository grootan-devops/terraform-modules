resource "aws_elasticache_serverless_cache" "this" {
  name                 = local.id
  description          = "${local.rendered_name} serverless ${var.engine} cache"
  engine               = var.engine
  major_engine_version = local.major_engine_version
  kms_key_id           = data.aws_kms_key.this.arn

  connection_type    = "vpc"
  subnet_ids         = var.network.subnet_ids
  security_group_ids = concat([aws_security_group.this.id], var.network.additional_security_group_ids)
  user_group_id      = local.user_group_id

  daily_snapshot_time      = var.backup.daily_time
  snapshot_retention_limit = var.backup.retention_days
  snapshot_arns_to_restore = length(var.backup.restore_snapshot_arns) > 0 ? var.backup.restore_snapshot_arns : null

  dynamic "cache_usage_limits" {
    for_each = local.data_storage_limited || local.ecpu_limited ? [1] : []

    content {
      dynamic "data_storage" {
        for_each = local.data_storage_limited ? [var.usage_limits.data_storage_gb] : []

        content {
          minimum = data_storage.value.minimum
          maximum = data_storage.value.maximum
          unit    = "GB"
        }
      }

      dynamic "ecpu_per_second" {
        for_each = local.ecpu_limited ? [var.usage_limits.ecpu_per_second] : []

        content {
          minimum = ecpu_per_second.value.minimum
          maximum = ecpu_per_second.value.maximum
        }
      }
    }
  }

  tags = local.tags

  lifecycle {
    precondition {
      condition     = alltrue([for subnet in values(data.aws_subnet.this) : subnet.vpc_id == var.network.vpc_id])
      error_message = "Every network.subnet_ids entry must be in network.vpc_id ${var.network.vpc_id}. Subnets elsewhere: ${jsonencode([for subnet in values(data.aws_subnet.this) : "${subnet.id} (${subnet.vpc_id})" if subnet.vpc_id != var.network.vpc_id])}."
    }

    precondition {
      condition     = length(distinct([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])) == length(var.network.subnet_ids)
      error_message = "network.subnet_ids must each be in a different Availability Zone. Got ${jsonencode([for subnet in values(data.aws_subnet.this) : subnet.availability_zone])}."
    }
  }
}
