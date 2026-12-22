# desired_capacity null leaves capacity to the group and to scaling policies owned elsewhere: the
# argument is optional and computed, so Terraform does not reset it.
resource "aws_autoscaling_group" "this" {
  name = local.rendered_name

  min_size         = var.group.min_size
  max_size         = var.group.max_size
  desired_capacity = var.group.desired_capacity

  vpc_zone_identifier = var.network.subnet_ids
  placement_group     = var.placement.group_name

  health_check_type         = local.health_check_type
  health_check_grace_period = var.group.health_check_grace_period
  default_instance_warmup   = var.group.default_instance_warmup
  termination_policies      = length(var.group.termination_policies) > 0 ? var.group.termination_policies : null
  protect_from_scale_in     = var.group.protect_from_scale_in
  max_instance_lifetime     = var.group.max_instance_lifetime
  wait_for_capacity_timeout = var.group.wait_for_capacity_timeout
  service_linked_role_arn   = var.group.service_linked_role_arn

  enabled_metrics     = var.group.group_metrics
  metrics_granularity = "1Minute"

  force_delete                     = false
  force_delete_warm_pool           = false
  ignore_failed_scaling_activities = false

  availability_zone_distribution {
    capacity_distribution_strategy = var.ha.az_distribution
  }

  # A numbered version (not $Latest or $Default) lets the instance refresh roll back.
  dynamic "launch_template" {
    for_each = local.use_mixed_instances ? [] : [aws_launch_template.this]

    content {
      id      = launch_template.value.id
      version = tostring(launch_template.value.latest_version)
    }
  }

  dynamic "mixed_instances_policy" {
    for_each = local.use_mixed_instances ? [aws_launch_template.this] : []

    content {
      instances_distribution {
        on_demand_base_capacity                  = var.purchase.on_demand_base_capacity
        on_demand_percentage_above_base_capacity = var.purchase.on_demand_percentage_above_base
        on_demand_allocation_strategy            = var.purchase.on_demand_allocation_strategy
        spot_allocation_strategy                 = var.purchase.spot_allocation_strategy
        spot_instance_pools                      = var.purchase.spot_instance_pools
        spot_max_price                           = var.purchase.spot_max_price
      }

      launch_template {
        launch_template_specification {
          launch_template_id = mixed_instances_policy.value.id
          version            = tostring(mixed_instances_policy.value.latest_version)
        }

        dynamic "override" {
          for_each = var.instance.types

          content {
            instance_type = override.value
          }
        }
      }
    }
  }

  dynamic "traffic_source" {
    for_each = var.target_group_arns

    content {
      identifier = traffic_source.value
      type       = "elbv2"
    }
  }

  dynamic "capacity_reservation_specification" {
    for_each = var.capacity_reservation.preference == null ? [] : [var.capacity_reservation]

    content {
      capacity_reservation_preference = capacity_reservation_specification.value.preference

      dynamic "capacity_reservation_target" {
        for_each = length(capacity_reservation_specification.value.ids) + length(capacity_reservation_specification.value.resource_group_arns) > 0 ? [capacity_reservation_specification.value] : []

        content {
          capacity_reservation_ids                 = length(capacity_reservation_target.value.ids) > 0 ? capacity_reservation_target.value.ids : null
          capacity_reservation_resource_group_arns = length(capacity_reservation_target.value.resource_group_arns) > 0 ? capacity_reservation_target.value.resource_group_arns : null
        }
      }
    }
  }

  dynamic "instance_refresh" {
    for_each = var.instance_refresh.enabled ? [var.instance_refresh] : []

    content {
      strategy = "Rolling"

      preferences {
        min_healthy_percentage       = instance_refresh.value.min_healthy_percentage
        max_healthy_percentage       = instance_refresh.value.max_healthy_percentage
        instance_warmup              = instance_refresh.value.instance_warmup == null ? null : tostring(instance_refresh.value.instance_warmup)
        auto_rollback                = instance_refresh.value.auto_rollback
        skip_matching                = instance_refresh.value.skip_matching
        checkpoint_percentages       = instance_refresh.value.checkpoint_percentages
        checkpoint_delay             = instance_refresh.value.checkpoint_delay == null ? null : tostring(instance_refresh.value.checkpoint_delay)
        scale_in_protected_instances = instance_refresh.value.scale_in_protected_instances
        standby_instances            = instance_refresh.value.standby_instances

        dynamic "alarm_specification" {
          for_each = length(instance_refresh.value.alarm_names) > 0 ? [instance_refresh.value.alarm_names] : []

          content {
            alarms = alarm_specification.value
          }
        }
      }
    }
  }

  dynamic "warm_pool" {
    for_each = var.warm_pool.create ? [var.warm_pool] : []

    content {
      pool_state                  = warm_pool.value.pool_state
      min_size                    = warm_pool.value.min_size
      max_group_prepared_capacity = warm_pool.value.max_group_prepared_capacity

      instance_reuse_policy {
        reuse_on_scale_in = warm_pool.value.reuse_on_scale_in
      }
    }
  }

  # Instance tags come from the launch template; group tags are not propagated.
  dynamic "tag" {
    for_each = local.tags

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  # The instance type (V9, V11, V26) and target group (V21) reads exist only for their postconditions;
  # the group is created after they pass.
  depends_on = [data.aws_ec2_instance_type.this, data.aws_lb_target_group.this]

  lifecycle {
    # V5
    precondition {
      condition     = var.ha.multi_az ? length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) >= 2 : length(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone])) == 1
      error_message = "ha.multi_az is ${var.ha.multi_az} and network.subnet_ids span the AZs ${jsonencode(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone]))}. Allowed: with multi_az = true, subnets in at least 2 AZs; with multi_az = false, every subnet in one AZ."
    }
    # V20
    precondition {
      condition     = alltrue([for arn in values(var.target_group_arns) : split(":", arn)[3] == data.aws_region.current.region && split(":", arn)[4] == data.aws_caller_identity.current.account_id && split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "target_group_arns ${jsonencode([for key, arn in var.target_group_arns : key if !(split(":", arn)[3] == data.aws_region.current.region && split(":", arn)[4] == data.aws_caller_identity.current.account_id && split(":", arn)[1] == data.aws_partition.current.partition)])} are not in account ${data.aws_caller_identity.current.account_id}, Region ${data.aws_region.current.region} and partition ${data.aws_partition.current.partition}. Allowed: target groups in the group's own account, Region and partition."
    }
  }
}
