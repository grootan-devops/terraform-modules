resource "aws_ecs_task_definition" "this" {
  for_each = var.services

  family                   = local.service[each.key].name
  requires_compatibilities = [local.compatibilities[local.service[each.key].runs_on]]
  network_mode             = "awsvpc"
  cpu                      = tostring(floor(each.value.vcpus * 1024))
  memory                   = tostring(each.value.memory_mib)
  task_role_arn            = local.role_arns[each.key]
  execution_role_arn       = local.execution_role_arns[each.key]
  container_definitions    = jsonencode(local.container_definitions[each.key])
  skip_destroy             = true
  tags                     = local.service[each.key].tags

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = upper(each.value.architecture)
  }

  dynamic "ephemeral_storage" {
    for_each = each.value.ephemeral_storage_gib[*]

    content {
      size_in_gib = ephemeral_storage.value
    }
  }

  dynamic "volume" {
    for_each = each.value.volumes

    content {
      name                = volume.key
      configure_at_launch = volume.value.ebs != null

      dynamic "efs_volume_configuration" {
        for_each = volume.value.efs[*]

        content {
          file_system_id     = element(split("/", efs_volume_configuration.value.file_system_arn), -1)
          transit_encryption = "ENABLED"

          authorization_config {
            access_point_id = element(split("/", efs_volume_configuration.value.access_point_arn), -1)
            iam             = "ENABLED"
          }
        }
      }

      dynamic "s3files_volume_configuration" {
        for_each = volume.value.s3_files[*]

        content {
          file_system_arn  = s3files_volume_configuration.value.file_system_arn
          access_point_arn = s3files_volume_configuration.value.access_point_arn
        }
      }
    }
  }
}

resource "terraform_data" "release_switch" {
  for_each = var.services

  triggers_replace = each.value.release.managed_by
}

resource "aws_ecs_service" "terraform" {
  for_each = { for label, item in var.services : label => item if item.release.managed_by == "terraform" }

  name                               = local.service[each.key].name
  cluster                            = local.cluster.arn
  task_definition                    = aws_ecs_task_definition.this[each.key].arn
  scheduling_strategy                = each.value.run_on_every_server ? "DAEMON" : "REPLICA"
  launch_type                        = each.value.run_on_every_server ? "EC2" : null
  desired_count                      = each.value.run_on_every_server ? null : each.value.copies.min
  availability_zone_rebalancing      = each.value.run_on_every_server ? null : coalesce(each.value.release.max_healthy, 200) > 100 ? "ENABLED" : "DISABLED"
  deployment_minimum_healthy_percent = coalesce(each.value.release.min_healthy, each.value.run_on_every_server ? 50 : 100)
  deployment_maximum_percent         = each.value.run_on_every_server ? null : coalesce(each.value.release.max_healthy, 200)
  health_check_grace_period_seconds  = length(each.value.load_balancers) + length(each.value.vpc_lattice) > 0 ? each.value.health_check_grace_seconds : null
  enable_execute_command             = each.value.shell_access
  enable_ecs_managed_tags            = true
  propagate_tags                     = "SERVICE"
  force_new_deployment               = true
  wait_for_steady_state              = each.value.release.wait_until_done
  tags                               = local.service[each.key].tags

  deployment_configuration {
    strategy             = lookup(local.release_strategies, each.value.release.type, null)
    bake_time_in_minutes = each.value.release.type == "rolling" ? null : tostring(coalesce(each.value.release.keep_old_minutes, 10))

    dynamic "canary_configuration" {
      for_each = each.value.release.type == "canary" ? [each.value.release] : []

      content {
        canary_percent              = coalesce(canary_configuration.value.canary_percent, 10)
        canary_bake_time_in_minutes = tostring(coalesce(canary_configuration.value.wait_minutes, 10))
      }
    }

    dynamic "linear_configuration" {
      for_each = each.value.release.type == "linear" ? [each.value.release] : []

      content {
        step_percent              = coalesce(linear_configuration.value.step_percent, 20)
        step_bake_time_in_minutes = tostring(coalesce(linear_configuration.value.wait_minutes, 10))
      }
    }

    dynamic "lifecycle_hook" {
      for_each = each.value.release.hooks

      content {
        target_type      = lifecycle_hook.value.pause == null ? "AWS_LAMBDA" : "PAUSE"
        lifecycle_stages = [for stage, value in local.hook_stages : value if contains(lifecycle_hook.value.stages, stage)]
        hook_target_arn  = lifecycle_hook.value.lambda_arn
        hook_details     = length(lifecycle_hook.value.details) > 0 ? jsonencode(lifecycle_hook.value.details) : null
        role_arn         = lifecycle_hook.value.pause == null ? local.service_infrastructure_role_arns[each.key] : null

        dynamic "timeout_configuration" {
          for_each = lifecycle_hook.value.pause[*]

          content {
            action             = upper(timeout_configuration.value.on_timeout)
            timeout_in_minutes = tostring(timeout_configuration.value.timeout_minutes)
          }
        }
      }
    }
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = each.value.release.auto_rollback
  }

  dynamic "alarms" {
    for_each = length(each.value.release.alarm_names) > 0 ? [each.value.release] : []

    content {
      enable      = true
      rollback    = alarms.value.auto_rollback
      alarm_names = alarms.value.alarm_names
    }
  }

  dynamic "capacity_provider_strategy" {
    for_each = local.service[each.key].capacity

    content {
      capacity_provider = local.capacity_providers[capacity_provider_strategy.key].name
      weight            = capacity_provider_strategy.value.weight
      base              = capacity_provider_strategy.value.base
    }
  }

  dynamic "ordered_placement_strategy" {
    for_each = each.value.placement.pack_by == null ? [] : [{ type = "spread", field = "attribute:ecs.availability-zone" }, { type = "binpack", field = each.value.placement.pack_by }]

    content {
      type  = ordered_placement_strategy.value.type
      field = ordered_placement_strategy.value.field
    }
  }

  dynamic "placement_constraints" {
    for_each = toset(each.value.placement.only_on)

    content {
      type       = "memberOf"
      expression = placement_constraints.value
    }
  }

  network_configuration {
    subnets          = local.service[each.key].subnet_ids
    security_groups  = local.service[each.key].security_group_ids
    assign_public_ip = each.value.network.public_ip
  }

  dynamic "load_balancer" {
    for_each = each.value.load_balancers

    content {
      target_group_arn = load_balancer.value.target_group_arn
      container_name   = local.service[each.key].port_owners[tostring(coalesce(load_balancer.value.port, each.value.port))]
      container_port   = coalesce(load_balancer.value.port, each.value.port)

      dynamic "advanced_configuration" {
        for_each = load_balancer.value.release[*]

        content {
          alternate_target_group_arn = advanced_configuration.value.other_target_group_arn
          production_listener_rule   = advanced_configuration.value.listener_rule_arn
          test_listener_rule         = advanced_configuration.value.test_listener_rule_arn
          role_arn                   = local.service_infrastructure_role_arns[each.key]
        }
      }
    }
  }

  dynamic "service_connect_configuration" {
    for_each = each.value.service_connect[*]

    content {
      enabled   = true
      namespace = service_connect_configuration.value.namespace_arn

      dynamic "log_configuration" {
        for_each = service_connect_configuration.value.access_logs ? [local.service[each.key].log_group_name] : []

        content {
          log_driver = "awslogs"
          options    = { awslogs-group = log_configuration.value, awslogs-region = terraform_data.region.output, awslogs-stream-prefix = "service-connect" }
        }
      }

      dynamic "access_log_configuration" {
        for_each = service_connect_configuration.value.access_logs ? ["JSON"] : []

        content {
          format                   = access_log_configuration.value
          include_query_parameters = "DISABLED"
        }
      }

      dynamic "service" {
        for_each = service_connect_configuration.value.endpoints

        content {
          port_name      = local.service[each.key].port_names[tostring(coalesce(service.value.port, each.value.port))]
          discovery_name = replace(service.key, ".", "-")

          client_alias {
            dns_name = service.key
            port     = coalesce(service.value.listen_port, service.value.port, each.value.port)

            dynamic "test_traffic_rules" {
              for_each = service.value.test_header[*]

              content {
                header {
                  name = test_traffic_rules.value.name

                  value {
                    exact = test_traffic_rules.value.value
                  }
                }
              }
            }
          }

          dynamic "timeout" {
            for_each = service.value.idle_timeout_seconds == null && service.value.request_timeout_seconds == null ? [] : [service.value]

            content {
              idle_timeout_seconds        = timeout.value.idle_timeout_seconds == null ? 300 : timeout.value.idle_timeout_seconds
              per_request_timeout_seconds = timeout.value.request_timeout_seconds == null ? 15 : timeout.value.request_timeout_seconds
            }
          }
        }
      }
    }
  }

  dynamic "vpc_lattice_configurations" {
    for_each = each.value.vpc_lattice

    content {
      target_group_arn = vpc_lattice_configurations.value.target_group_arn
      port_name        = local.service[each.key].port_names[tostring(coalesce(vpc_lattice_configurations.value.port, each.value.port))]
      role_arn         = local.service_infrastructure_role_arns[each.key]
    }
  }

  dynamic "service_registries" {
    for_each = each.value.cloud_map[*]

    content {
      registry_arn   = service_registries.value.registry_arn
      container_name = service_registries.value.port == null ? null : local.service[each.key].port_owners[tostring(service_registries.value.port)]
      container_port = service_registries.value.port
    }
  }

  dynamic "volume_configuration" {
    for_each = local.service[each.key].ebs

    content {
      name = volume_configuration.value.name

      managed_ebs_volume {
        role_arn         = local.service_infrastructure_role_arns[each.key]
        encrypted        = true
        kms_key_id       = local.key_arn
        size_in_gb       = volume_configuration.value.size_gib
        snapshot_id      = volume_configuration.value.snapshot_id
        volume_type      = volume_configuration.value.type
        iops             = volume_configuration.value.iops
        throughput       = volume_configuration.value.throughput
        file_system_type = volume_configuration.value.file_system

        tag_specifications {
          resource_type  = "volume"
          propagate_tags = "SERVICE"
        }
      }
    }
  }

  timeouts {
    create = "${local.service[each.key].release_minutes}m"
    update = "${local.service[each.key].release_minutes}m"
  }

  depends_on = [
    terraform_data.release_switch,
    aws_ecs_cluster_capacity_providers.this,
    aws_ecs_daemon.this,
    module.role,
    module.execution_role,
    module.service_infrastructure_role,
    module.log_group,
  ]

  lifecycle {
    ignore_changes = [desired_count]

    precondition {
      condition     = local.service[each.key].one_zone || length(distinct(local.service_zones[each.key])) >= 2
      error_message = "services[\"${each.key}\"] has subnets in one zone only. Add a subnet in another zone, or set network.one_zone = true."
    }

    precondition {
      condition     = length(local.zones_without_arm[each.key]) == 0
      error_message = "services[\"${each.key}\"] has a subnet in ${join(", ", local.zones_without_arm[each.key])}, which is the zone use1-az3 of your account. Fargate has no ARM there. Take subnets in other zones, or build the image for x86_64 and set architecture = \"x86_64\"."
    }

    postcondition {
      condition     = length(each.value.release.alarm_names) > 0 || length([for watch in self.alarms : watch if watch.enable]) == 0
      error_message = "services[\"${each.key}\"] has no release.alarm_names any more, but AWS still watches the old ones: the provider cannot turn this off. Do it once with the AWS CLI, see the README, and plan again."
    }
  }
}

resource "aws_ecs_service" "pipeline" {
  for_each = { for label, item in var.services : label => item if item.release.managed_by == "pipeline" }

  name                               = local.service[each.key].name
  cluster                            = local.cluster.arn
  task_definition                    = aws_ecs_task_definition.this[each.key].arn
  scheduling_strategy                = each.value.run_on_every_server ? "DAEMON" : "REPLICA"
  launch_type                        = each.value.run_on_every_server ? "EC2" : null
  desired_count                      = each.value.run_on_every_server ? null : each.value.copies.min
  availability_zone_rebalancing      = each.value.run_on_every_server ? null : coalesce(each.value.release.max_healthy, 200) > 100 ? "ENABLED" : "DISABLED"
  deployment_minimum_healthy_percent = coalesce(each.value.release.min_healthy, each.value.run_on_every_server ? 50 : 100)
  deployment_maximum_percent         = each.value.run_on_every_server ? null : coalesce(each.value.release.max_healthy, 200)
  health_check_grace_period_seconds  = length(each.value.load_balancers) + length(each.value.vpc_lattice) > 0 ? each.value.health_check_grace_seconds : null
  enable_execute_command             = each.value.shell_access
  enable_ecs_managed_tags            = true
  propagate_tags                     = "SERVICE"
  force_new_deployment               = true
  wait_for_steady_state              = each.value.release.wait_until_done
  tags                               = local.service[each.key].tags

  deployment_configuration {
    strategy             = lookup(local.release_strategies, each.value.release.type, null)
    bake_time_in_minutes = each.value.release.type == "rolling" ? null : tostring(coalesce(each.value.release.keep_old_minutes, 10))

    dynamic "canary_configuration" {
      for_each = each.value.release.type == "canary" ? [each.value.release] : []

      content {
        canary_percent              = coalesce(canary_configuration.value.canary_percent, 10)
        canary_bake_time_in_minutes = tostring(coalesce(canary_configuration.value.wait_minutes, 10))
      }
    }

    dynamic "linear_configuration" {
      for_each = each.value.release.type == "linear" ? [each.value.release] : []

      content {
        step_percent              = coalesce(linear_configuration.value.step_percent, 20)
        step_bake_time_in_minutes = tostring(coalesce(linear_configuration.value.wait_minutes, 10))
      }
    }

    dynamic "lifecycle_hook" {
      for_each = each.value.release.hooks

      content {
        target_type      = lifecycle_hook.value.pause == null ? "AWS_LAMBDA" : "PAUSE"
        lifecycle_stages = [for stage, value in local.hook_stages : value if contains(lifecycle_hook.value.stages, stage)]
        hook_target_arn  = lifecycle_hook.value.lambda_arn
        hook_details     = length(lifecycle_hook.value.details) > 0 ? jsonencode(lifecycle_hook.value.details) : null
        role_arn         = lifecycle_hook.value.pause == null ? local.service_infrastructure_role_arns[each.key] : null

        dynamic "timeout_configuration" {
          for_each = lifecycle_hook.value.pause[*]

          content {
            action             = upper(timeout_configuration.value.on_timeout)
            timeout_in_minutes = tostring(timeout_configuration.value.timeout_minutes)
          }
        }
      }
    }
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = each.value.release.auto_rollback
  }

  dynamic "alarms" {
    for_each = length(each.value.release.alarm_names) > 0 ? [each.value.release] : []

    content {
      enable      = true
      rollback    = alarms.value.auto_rollback
      alarm_names = alarms.value.alarm_names
    }
  }

  dynamic "capacity_provider_strategy" {
    for_each = local.service[each.key].capacity

    content {
      capacity_provider = local.capacity_providers[capacity_provider_strategy.key].name
      weight            = capacity_provider_strategy.value.weight
      base              = capacity_provider_strategy.value.base
    }
  }

  dynamic "ordered_placement_strategy" {
    for_each = each.value.placement.pack_by == null ? [] : [{ type = "spread", field = "attribute:ecs.availability-zone" }, { type = "binpack", field = each.value.placement.pack_by }]

    content {
      type  = ordered_placement_strategy.value.type
      field = ordered_placement_strategy.value.field
    }
  }

  dynamic "placement_constraints" {
    for_each = toset(each.value.placement.only_on)

    content {
      type       = "memberOf"
      expression = placement_constraints.value
    }
  }

  network_configuration {
    subnets          = local.service[each.key].subnet_ids
    security_groups  = local.service[each.key].security_group_ids
    assign_public_ip = each.value.network.public_ip
  }

  dynamic "load_balancer" {
    for_each = each.value.load_balancers

    content {
      target_group_arn = load_balancer.value.target_group_arn
      container_name   = local.service[each.key].port_owners[tostring(coalesce(load_balancer.value.port, each.value.port))]
      container_port   = coalesce(load_balancer.value.port, each.value.port)

      dynamic "advanced_configuration" {
        for_each = load_balancer.value.release[*]

        content {
          alternate_target_group_arn = advanced_configuration.value.other_target_group_arn
          production_listener_rule   = advanced_configuration.value.listener_rule_arn
          test_listener_rule         = advanced_configuration.value.test_listener_rule_arn
          role_arn                   = local.service_infrastructure_role_arns[each.key]
        }
      }
    }
  }

  dynamic "service_connect_configuration" {
    for_each = each.value.service_connect[*]

    content {
      enabled   = true
      namespace = service_connect_configuration.value.namespace_arn

      dynamic "log_configuration" {
        for_each = service_connect_configuration.value.access_logs ? [local.service[each.key].log_group_name] : []

        content {
          log_driver = "awslogs"
          options    = { awslogs-group = log_configuration.value, awslogs-region = terraform_data.region.output, awslogs-stream-prefix = "service-connect" }
        }
      }

      dynamic "access_log_configuration" {
        for_each = service_connect_configuration.value.access_logs ? ["JSON"] : []

        content {
          format                   = access_log_configuration.value
          include_query_parameters = "DISABLED"
        }
      }

      dynamic "service" {
        for_each = service_connect_configuration.value.endpoints

        content {
          port_name      = local.service[each.key].port_names[tostring(coalesce(service.value.port, each.value.port))]
          discovery_name = replace(service.key, ".", "-")

          client_alias {
            dns_name = service.key
            port     = coalesce(service.value.listen_port, service.value.port, each.value.port)

            dynamic "test_traffic_rules" {
              for_each = service.value.test_header[*]

              content {
                header {
                  name = test_traffic_rules.value.name

                  value {
                    exact = test_traffic_rules.value.value
                  }
                }
              }
            }
          }

          dynamic "timeout" {
            for_each = service.value.idle_timeout_seconds == null && service.value.request_timeout_seconds == null ? [] : [service.value]

            content {
              idle_timeout_seconds        = timeout.value.idle_timeout_seconds == null ? 300 : timeout.value.idle_timeout_seconds
              per_request_timeout_seconds = timeout.value.request_timeout_seconds == null ? 15 : timeout.value.request_timeout_seconds
            }
          }
        }
      }
    }
  }

  dynamic "vpc_lattice_configurations" {
    for_each = each.value.vpc_lattice

    content {
      target_group_arn = vpc_lattice_configurations.value.target_group_arn
      port_name        = local.service[each.key].port_names[tostring(coalesce(vpc_lattice_configurations.value.port, each.value.port))]
      role_arn         = local.service_infrastructure_role_arns[each.key]
    }
  }

  dynamic "service_registries" {
    for_each = each.value.cloud_map[*]

    content {
      registry_arn   = service_registries.value.registry_arn
      container_name = service_registries.value.port == null ? null : local.service[each.key].port_owners[tostring(service_registries.value.port)]
      container_port = service_registries.value.port
    }
  }

  dynamic "volume_configuration" {
    for_each = local.service[each.key].ebs

    content {
      name = volume_configuration.value.name

      managed_ebs_volume {
        role_arn         = local.service_infrastructure_role_arns[each.key]
        encrypted        = true
        kms_key_id       = local.key_arn
        size_in_gb       = volume_configuration.value.size_gib
        snapshot_id      = volume_configuration.value.snapshot_id
        volume_type      = volume_configuration.value.type
        iops             = volume_configuration.value.iops
        throughput       = volume_configuration.value.throughput
        file_system_type = volume_configuration.value.file_system

        tag_specifications {
          resource_type  = "volume"
          propagate_tags = "SERVICE"
        }
      }
    }
  }

  timeouts {
    create = "${local.service[each.key].release_minutes}m"
    update = "${local.service[each.key].release_minutes}m"
  }

  depends_on = [
    terraform_data.release_switch,
    aws_ecs_cluster_capacity_providers.this,
    aws_ecs_daemon.this,
    module.role,
    module.execution_role,
    module.service_infrastructure_role,
    module.log_group,
  ]

  lifecycle {
    ignore_changes = [desired_count, task_definition]

    precondition {
      condition     = local.service[each.key].one_zone || length(distinct(local.service_zones[each.key])) >= 2
      error_message = "services[\"${each.key}\"] has subnets in one zone only. Add a subnet in another zone, or set network.one_zone = true."
    }

    precondition {
      condition     = length(local.zones_without_arm[each.key]) == 0
      error_message = "services[\"${each.key}\"] has a subnet in ${join(", ", local.zones_without_arm[each.key])}, which is the zone use1-az3 of your account. Fargate has no ARM there. Take subnets in other zones, or build the image for x86_64 and set architecture = \"x86_64\"."
    }

    postcondition {
      condition     = length(each.value.release.alarm_names) > 0 || length([for watch in self.alarms : watch if watch.enable]) == 0
      error_message = "services[\"${each.key}\"] has no release.alarm_names any more, but AWS still watches the old ones: the provider cannot turn this off. Do it once with the AWS CLI, see the README, and plan again."
    }
  }
}
