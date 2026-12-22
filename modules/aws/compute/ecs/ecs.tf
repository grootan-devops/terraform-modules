resource "aws_ecs_cluster" "this" {
  name = local.rendered_name

  setting {
    name  = "containerInsights"
    value = var.cluster.container_insights
  }

  configuration {
    execute_command_configuration {
      kms_key_id = data.aws_kms_key.this.key_id
      logging    = "OVERRIDE"

      log_configuration {
        cloud_watch_encryption_enabled = true
        cloud_watch_log_group_name     = aws_cloudwatch_log_group.exec["this"].name
      }
    }

    managed_storage_configuration {
      fargate_ephemeral_storage_kms_key_id = var.kms_key_arn
    }
  }

  tags = merge(local.tags, { Name = local.rendered_name })
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  cluster_name       = aws_ecs_cluster.this.name
  capacity_providers = local.capacity_providers

  dynamic "default_capacity_provider_strategy" {
    for_each = { for index, item in var.capacity.default_strategy : tostring(index) => item }
    content {
      capacity_provider = default_capacity_provider_strategy.value.provider
      weight            = default_capacity_provider_strategy.value.weight
      base              = default_capacity_provider_strategy.value.base
    }
  }
}
