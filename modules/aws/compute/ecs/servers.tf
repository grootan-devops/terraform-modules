resource "terraform_data" "spot" {
  for_each = var.managed_servers

  input = each.value.spot

  lifecycle {
    ignore_changes = [input]
  }
}

resource "aws_ecs_capacity_provider" "managed" {
  for_each = var.managed_servers

  name    = local.capacity_providers[each.key].name
  cluster = aws_ecs_cluster.this[0].name
  tags    = merge(local.tags, { Name = local.capacity_providers[each.key].name })

  managed_instances_provider {
    infrastructure_role_arn = local.infrastructure_role_arn
    propagate_tags          = "CAPACITY_PROVIDER"

    auto_repair_configuration {
      actions_status = "ENABLED"
    }

    dynamic "infrastructure_optimization" {
      for_each = each.value.idle_seconds[*]

      content {
        scale_in_after = infrastructure_optimization.value
      }
    }

    instance_launch_template {
      capacity_option_type     = each.value.spot ? "SPOT" : "ON_DEMAND"
      ec2_instance_profile_arn = aws_iam_instance_profile.servers[0].arn
      monitoring               = each.value.detailed_monitoring ? "DETAILED" : "BASIC"

      network_configuration {
        subnets         = each.value.subnet_ids
        security_groups = each.value.security_group_ids
      }

      storage_configuration {
        storage_size_gib = each.value.disk_size_gib
      }

      dynamic "instance_requirements" {
        for_each = local.server_limits[each.key]

        content {
          allowed_instance_types = length(each.value.instance_types) > 0 ? each.value.instance_types : null
          burstable_performance  = length(each.value.instance_types) > 0 ? "included" : null
          instance_generations   = length(each.value.instance_types) > 0 ? null : ["current"]
          accelerator_types      = each.value.gpus == null ? null : ["gpu"]

          vcpu_count {
            min = instance_requirements.value.vcpus.min
            max = instance_requirements.value.vcpus.max
          }

          memory_mib {
            min = instance_requirements.value.memory_gib.min * 1024
            max = instance_requirements.value.memory_gib.max == null ? null : instance_requirements.value.memory_gib.max * 1024
          }

          dynamic "accelerator_count" {
            for_each = each.value.gpus[*]

            content {
              min = accelerator_count.value.min
              max = accelerator_count.value.max
            }
          }
        }
      }
    }
  }

  depends_on = [module.infrastructure_role, module.server_role]

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = terraform_data.spot[each.key].output == each.value.spot
      error_message = "managed_servers[\"${each.key}\"].spot cannot change: AWS would have to delete these servers while tasks run on them. Add another label, move the services to it, and then remove this one."
    }

    precondition {
      condition     = each.value.one_zone || length(distinct([for key in local.server_subnets[each.key] : data.aws_subnet.servers[key].availability_zone])) >= 2
      error_message = "managed_servers[\"${each.key}\"] has subnets in one zone only. Add a subnet in another zone, or set one_zone = true."
    }

    precondition {
      condition     = each.value.public_ips || alltrue([for key in local.server_subnets[each.key] : !data.aws_subnet.servers[key].map_public_ip_on_launch])
      error_message = "managed_servers[\"${each.key}\"] has a subnet that gives servers a public address. Use private subnets, or set public_ips = true."
    }
  }
}

resource "terraform_data" "group" {
  for_each = var.own_servers

  input = each.value.auto_scaling_group_arn

  lifecycle {
    ignore_changes = [input]
  }
}

resource "aws_ecs_capacity_provider" "own" {
  for_each = var.own_servers

  name = local.capacity_providers[each.key].name
  tags = merge(local.tags, { Name = local.capacity_providers[each.key].name })

  auto_scaling_group_provider {
    auto_scaling_group_arn         = each.value.auto_scaling_group_arn
    managed_draining               = "ENABLED"
    managed_termination_protection = each.value.protect ? "ENABLED" : "DISABLED"

    managed_scaling {
      status                 = "ENABLED"
      target_capacity        = each.value.target_percent
      instance_warmup_period = each.value.warmup_seconds
    }
  }

  lifecycle {
    create_before_destroy = true

    precondition {
      condition     = terraform_data.group[each.key].output == each.value.auto_scaling_group_arn
      error_message = "own_servers[\"${each.key}\"].auto_scaling_group_arn cannot change: AWS does not delete a capacity provider that the cluster uses. Add another label, move the services to it, and then remove this one."
    }
  }
}

module "infrastructure_role" {
  source = "../../security/iam/role"
  count  = length(var.managed_servers) > 0 && var.managed_server_roles.infrastructure_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ecs-infrastructure-${terraform_data.region.output}"
  description              = "Lets ECS start and end the managed servers of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["ecs.amazonaws.com"]
  managed_policy_arns      = concat(["arn:${local.partition}:iam::aws:policy/AmazonECSInfrastructureRolePolicyForManagedInstances"], var.managed_server_roles.infrastructure_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = { pass-server-role = { json = jsonencode({ Version = "2012-10-17", Statement = local.pass_server_role_statements }) } }
}

module "server_role" {
  source = "../../security/iam/role"
  count  = length(var.managed_servers) > 0 && var.managed_server_roles.server_role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-ecs-servers-${terraform_data.region.output}"
  description              = "Lets the managed servers join the cluster ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["ec2.amazonaws.com"]
  managed_policy_arns      = concat(["arn:${local.partition}:iam::aws:policy/AmazonECSInstanceRolePolicyForManagedInstances"], var.managed_server_roles.server_policy_arns)
  permissions_boundary_arn = var.permissions_boundary_arn
}

resource "aws_iam_instance_profile" "servers" {
  count = length(var.managed_servers) > 0 ? 1 : 0

  name = "${local.short_name}-ecs-servers-${terraform_data.region.output}"
  role = var.managed_server_roles.server_role == null ? one(module.server_role[*].name) : element(split("/", var.managed_server_roles.server_role.arn), -1)
  tags = local.tags
}
