resource "aws_ecs_daemon_task_definition" "this" {
  for_each = var.daemons

  family             = "${local.rendered_name}-${each.key}"
  cpu                = tostring(floor(each.value.vcpus * 1024))
  memory             = tostring(each.value.memory_mib)
  execution_role_arn = each.value.execution_role == null ? module.daemon_execution_role[each.key].arn : each.value.execution_role.arn
  task_role_arn      = local.daemon_role_arns[each.key]
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  container_definition {
    name                     = each.key
    image                    = each.value.image
    essential                = true
    cpu                      = floor(each.value.vcpus * 1024)
    memory                   = each.value.memory_mib
    command                  = length(each.value.command) > 0 ? each.value.command : null
    user                     = each.value.user
    privileged               = each.value.privileged
    readonly_root_filesystem = each.value.read_only
    stop_timeout             = each.value.stop_timeout_seconds

    dynamic "environment" {
      for_each = each.value.environment_variables

      content {
        name  = environment.key
        value = environment.value
      }
    }

    dynamic "secret" {
      for_each = each.value.secrets

      content {
        name       = secret.key
        value_from = secret.value
      }
    }

    dynamic "health_check" {
      for_each = each.value.health_check[*]

      content {
        command      = contains(["CMD", "CMD-SHELL"], health_check.value.command[0]) ? health_check.value.command : concat(["CMD"], health_check.value.command)
        interval     = health_check.value.interval_seconds
        timeout      = health_check.value.timeout_seconds
        retries      = health_check.value.retries
        start_period = health_check.value.start_period_seconds
      }
    }

    dynamic "linux_parameters" {
      for_each = length(each.value.capabilities) + length(each.value.drop_capabilities) + length(each.value.temp_folders) > 0 ? [each.value] : []

      content {
        dynamic "capabilities" {
          for_each = length(linux_parameters.value.capabilities) + length(linux_parameters.value.drop_capabilities) > 0 ? [linux_parameters.value] : []

          content {
            add  = length(capabilities.value.capabilities) > 0 ? sort(capabilities.value.capabilities) : null
            drop = length(capabilities.value.drop_capabilities) > 0 ? sort(capabilities.value.drop_capabilities) : null
          }
        }

        dynamic "tmpfs" {
          for_each = linux_parameters.value.temp_folders

          content {
            container_path = tmpfs.key
            size           = tmpfs.value
          }
        }
      }
    }

    dynamic "restart_policy" {
      for_each = each.value.restart[*]

      content {
        enabled                = true
        restart_attempt_period = restart_policy.value.after_seconds
        ignored_exit_codes     = length(restart_policy.value.ignored_exit_codes) > 0 ? restart_policy.value.ignored_exit_codes : null
      }
    }

    dynamic "ulimit" {
      for_each = each.value.limits

      content {
        name       = ulimit.key
        soft_limit = ulimit.value.soft
        hard_limit = ulimit.value.hard
      }
    }

    dynamic "log_configuration" {
      for_each = each.value.logs.create ? [module.daemon_log_group[each.key]] : []

      content {
        log_driver = "awslogs"
        options = {
          awslogs-group         = log_configuration.value.name
          awslogs-region        = terraform_data.region.output
          awslogs-stream-prefix = "daemon"
        }
      }
    }

    dynamic "mount_point" {
      for_each = each.value.host_folders

      content {
        source_volume  = mount_point.key
        container_path = mount_point.value.path
        read_only      = mount_point.value.read_only
      }
    }
  }

  dynamic "volume" {
    for_each = each.value.host_folders

    content {
      name = volume.key

      host {
        source_path = volume.value.host_path
      }
    }
  }

  depends_on = [module.daemon_execution_role, module.daemon_role]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_ecs_daemon" "this" {
  for_each = var.daemons

  name                       = "${local.rendered_name}-${each.key}"
  cluster_arn                = aws_ecs_cluster.this[0].arn
  daemon_task_definition_arn = aws_ecs_daemon_task_definition.this[each.key].arn
  capacity_provider_arns     = [for label in local.daemon_servers[each.key] : aws_ecs_capacity_provider.managed[label].arn]
  enable_ecs_managed_tags    = true
  propagate_tags             = "DAEMON"
  tags                       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  deployment_configuration {
    drain_percent        = each.value.drain_percent
    bake_time_in_minutes = each.value.wait_minutes

    dynamic "alarms" {
      for_each = length(each.value.alarm_names) > 0 ? [each.value.alarm_names] : []

      content {
        alarm_names = alarms.value
        enable      = true
      }
    }
  }

  depends_on = [aws_ecs_cluster_capacity_providers.this]
}

module "daemon_log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = { for label, daemon in var.daemons : label => daemon if daemon.logs.create }

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-ecs"
  tags              = var.tags
  log_group_name    = "/aws/ecs/${local.rendered_name}/daemon-${each.key}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = each.value.logs.retention_in_days
}

module "daemon_execution_role" {
  source   = "../../security/iam/role"
  for_each = { for label, daemon in var.daemons : label => daemon if daemon.execution_role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ecs-daemon-start-${each.key}-${terraform_data.region.output}"
  description              = "Starts the daemon ${local.rendered_name}-${each.key}."
  tags                     = var.tags
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = each.value.execution_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = { start-daemon = { json = jsonencode({ Version = "2012-10-17", Statement = local.daemon_execution_statements[each.key] }) } }
}

module "daemon_role" {
  source   = "../../security/iam/role"
  for_each = { for label, daemon in var.daemons : label => daemon if daemon.role == null }

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ecs-daemon-${each.key}-${terraform_data.region.output}"
  description              = "Rights of the code in the daemon ${local.rendered_name}-${each.key}."
  tags                     = var.tags
  trusted_services         = ["ecs-tasks.amazonaws.com"]
  trust_conditions         = local.task_trust
  managed_policy_arns      = each.value.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn
  inline_policies          = { for name, policy in each.value.inline_policies : name => { json = policy } }
}
