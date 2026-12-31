resource "aws_autoscaling_group" "this" {
  for_each = local.group

  name                      = local.rendered_name
  min_size                  = each.value.min_size
  max_size                  = each.value.max_size
  desired_capacity          = each.value.desired_size
  vpc_zone_identifier       = each.value.subnet_ids
  placement_group           = local.placement_group
  health_check_type         = length(var.target_group_arns) > 0 ? "ELB" : "EC2"
  health_check_grace_period = each.value.health_check_grace
  default_instance_warmup   = each.value.warmup_seconds
  max_instance_lifetime     = each.value.max_age_days * 86400
  protect_from_scale_in     = each.value.scale_in_protection
  termination_policies      = length(each.value.termination_policies) > 0 ? each.value.termination_policies : null
  wait_for_capacity_timeout = each.value.wait_for_capacity
  suspended_processes       = length(each.value.suspended_processes) > 0 ? each.value.suspended_processes : null
  capacity_rebalance        = var.spot != null
  metrics_granularity       = "1Minute"
  enabled_metrics           = ["GroupDesiredCapacity", "GroupInServiceInstances", "GroupMaxSize", "GroupMinSize", "GroupPendingInstances", "GroupStandbyInstances", "GroupTerminatingInstances", "GroupTotalInstances"]

  availability_zone_distribution {
    capacity_distribution_strategy = "balanced-best-effort"
  }

  instance_maintenance_policy {
    min_healthy_percentage = var.rolling_update.min_healthy
    max_healthy_percentage = var.rolling_update.max_healthy
  }

  dynamic "instance_lifecycle_policy" {
    for_each = each.value.on_abandoned_hook[*]

    content {
      retention_triggers {
        terminate_hook_abandon = instance_lifecycle_policy.value
      }
    }
  }

  dynamic "launch_template" {
    for_each = local.mixed ? [] : [aws_launch_template.this[each.key]]

    content {
      id      = launch_template.value.id
      version = tostring(launch_template.value.latest_version)
    }
  }

  dynamic "mixed_instances_policy" {
    for_each = local.mixed ? [aws_launch_template.this[each.key]] : []

    content {
      instances_distribution {
        on_demand_allocation_strategy            = "prioritized"
        on_demand_base_capacity                  = try(var.spot.on_demand_base, 0)
        on_demand_percentage_above_base_capacity = 100 - try(var.spot.percent, 0)
        spot_allocation_strategy                 = "price-capacity-optimized"
        spot_max_price                           = try(var.spot.max_price, null)
      }

      launch_template {
        launch_template_specification {
          launch_template_id = mixed_instances_policy.value.id
          version            = tostring(mixed_instances_policy.value.latest_version)
        }

        dynamic "override" {
          for_each = local.instance_types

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
    for_each = var.capacity_reservation[*]

    content {
      capacity_reservation_preference = capacity_reservation_specification.value.only ? "capacity-reservations-only" : "capacity-reservations-first"

      capacity_reservation_target {
        capacity_reservation_ids                 = capacity_reservation_specification.value.resource_group_arn == null ? local.reservation_ids : null
        capacity_reservation_resource_group_arns = capacity_reservation_specification.value.resource_group_arn == null ? null : [capacity_reservation_specification.value.resource_group_arn]
      }
    }
  }

  dynamic "instance_refresh" {
    for_each = var.rolling_update.enabled ? [var.rolling_update] : []

    content {
      strategy = "Rolling"

      preferences {
        min_healthy_percentage       = instance_refresh.value.min_healthy
        max_healthy_percentage       = instance_refresh.value.max_healthy
        auto_rollback                = instance_refresh.value.auto_rollback
        skip_matching                = true
        instance_warmup              = tostring(each.value.warmup_seconds)
        checkpoint_percentages       = try(instance_refresh.value.checkpoints.percentages, null)
        checkpoint_delay             = try(tostring(instance_refresh.value.checkpoints.wait_seconds), null)
        scale_in_protected_instances = instance_refresh.value.protected_servers
        standby_instances            = instance_refresh.value.standby_servers

        dynamic "alarm_specification" {
          for_each = length(instance_refresh.value.alarm_names) > 0 ? [instance_refresh.value.alarm_names] : []

          content {
            alarms = alarm_specification.value
          }
        }
      }
    }
  }

  dynamic "initial_lifecycle_hook" {
    for_each = local.hooks

    content {
      name                    = initial_lifecycle_hook.key
      lifecycle_transition    = initial_lifecycle_hook.value.transition
      default_result          = initial_lifecycle_hook.value.result
      heartbeat_timeout       = initial_lifecycle_hook.value.timeout
      notification_metadata   = initial_lifecycle_hook.value.metadata
      notification_target_arn = initial_lifecycle_hook.value.target_arn
      role_arn                = initial_lifecycle_hook.value.role_arn
    }
  }

  dynamic "warm_pool" {
    for_each = var.warm_pool[*]

    content {
      pool_state                  = warm_pool.value.state
      min_size                    = warm_pool.value.min_size
      max_group_prepared_capacity = warm_pool.value.max_prepared

      instance_reuse_policy {
        reuse_on_scale_in = warm_pool.value.reuse
      }
    }
  }

  dynamic "tag" {
    for_each = local.tags

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = false
    }
  }

  lifecycle {
    ignore_changes = [initial_lifecycle_hook]

    precondition {
      condition     = each.value.one_zone ? length(distinct(data.aws_subnet.this[*].availability_zone)) == 1 : length(distinct(data.aws_subnet.this[*].availability_zone)) >= 2
      error_message = "group.subnet_ids are in ${join(", ", distinct(data.aws_subnet.this[*].availability_zone))}. They must be in at least two zones, or in exactly one with one_zone = true."
    }
  }
}

resource "aws_autoscaling_lifecycle_hook" "this" {
  for_each = local.hooks

  name                    = each.key
  autoscaling_group_name  = aws_autoscaling_group.this["this"].name
  lifecycle_transition    = each.value.transition
  default_result          = each.value.result
  heartbeat_timeout       = each.value.timeout
  notification_metadata   = each.value.metadata
  notification_target_arn = each.value.target_arn
  role_arn                = each.value.role_arn
}
