#trivy:ignore:AWS-0034
resource "aws_ecs_cluster" "this" {
  count = var.existing_cluster == null ? 1 : 0

  name = local.rendered_name
  tags = local.tags

  setting {
    name  = "containerInsights"
    value = { off = "disabled", basic = "enabled", enhanced = "enhanced" }[var.cluster.container_insights]
  }

  configuration {
    execute_command_configuration {
      kms_key_id = var.cluster.shell_logs ? var.kms_key_arn : null
      logging    = var.cluster.shell_logs ? "OVERRIDE" : "DEFAULT"

      dynamic "log_configuration" {
        for_each = module.shell_log_group

        content {
          cloud_watch_encryption_enabled = var.encryption == "customer_key"
          cloud_watch_log_group_name     = log_configuration.value.name
        }
      }
    }

    dynamic "managed_storage_configuration" {
      for_each = data.aws_kms_key.this

      content {
        fargate_ephemeral_storage_kms_key_id = var.kms_key_arn
        kms_key_id                           = var.kms_key_arn
      }
    }
  }

  dynamic "service_connect_defaults" {
    for_each = var.cluster.namespace[*]

    content {
      namespace = service_connect_defaults.value.arn
    }
  }

  depends_on = [module.insights_log_group]
}

resource "aws_ecs_cluster_capacity_providers" "this" {
  count = var.existing_cluster == null ? 1 : 0

  cluster_name = aws_ecs_cluster.this[0].name

  capacity_providers = concat(
    ["FARGATE", "FARGATE_SPOT"],
    [for provider in values(aws_ecs_capacity_provider.managed) : provider.name],
    [for provider in values(aws_ecs_capacity_provider.own) : provider.name],
  )

  dynamic "default_capacity_provider_strategy" {
    for_each = var.cluster.default_capacity

    content {
      capacity_provider = lookup(local.capacity_providers, default_capacity_provider_strategy.key, { name = "unknown", runs_on = "unknown" }).name
      weight            = default_capacity_provider_strategy.value.weight
      base              = default_capacity_provider_strategy.value.base
    }
  }

  lifecycle {
    precondition {
      condition     = length(local.default_kinds) <= 1 && !contains(local.default_kinds, "unknown")
      error_message = "cluster.default_capacity takes fargate and fargate_spot, or labels of managed_servers, or labels of own_servers, never mixed. Got: ${join(", ", keys(var.cluster.default_capacity))}."
    }
  }
}

module "shell_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.existing_cluster == null && var.cluster.shell_logs ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-ecs"
  tags              = var.tags
  log_group_name    = "/aws/ecs/${local.rendered_name}/shell"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.cluster.log_retention_in_days
}

module "insights_log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.existing_cluster == null && var.cluster.container_insights != "off" ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-ecs"
  tags              = var.tags
  log_group_name    = "/aws/ecs/containerinsights/${local.rendered_name}/performance"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.cluster.log_retention_in_days
}
