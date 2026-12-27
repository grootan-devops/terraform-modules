resource "aws_launch_template" "node" {
  for_each = local.node_groups

  name                   = "${local.rendered_name}-${each.key}"
  description            = "Nodes ${each.key} of ${local.rendered_name}"
  update_default_version = true
  image_id               = each.value.image_id
  instance_type          = length(each.value.instance_types) == 1 ? each.value.instance_types[0] : null
  key_name               = each.value.key_name
  user_data              = each.value.user_data == null ? null : base64encode(each.value.user_data)
  vpc_security_group_ids = length(each.value.security_group_ids) > 0 ? concat([local.cluster_security_group_id], each.value.security_group_ids) : null
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = each.value.metadata.imdsv2_only ? "required" : "optional"
    http_put_response_hop_limit = each.value.metadata.hop_limit
  }

  monitoring {
    enabled = each.value.detailed_monitoring
  }

  dynamic "block_device_mappings" {
    for_each = local.node_disks[each.key]

    content {
      device_name = block_device_mappings.value.device

      ebs {
        encrypted             = tostring(each.value.encryption != "off")
        kms_key_id            = each.value.disk_key
        snapshot_id           = block_device_mappings.value.snapshot
        volume_size           = block_device_mappings.value.size
        volume_type           = each.value.disk.type
        iops                  = each.value.disk.iops
        throughput            = each.value.disk.throughput
        delete_on_termination = "true"
      }
    }
  }

  dynamic "capacity_reservation_specification" {
    for_each = each.value.capacity_reservation[*]

    content {
      capacity_reservation_target {
        capacity_reservation_id                 = capacity_reservation_specification.value.id
        capacity_reservation_resource_group_arn = capacity_reservation_specification.value.resource_group_arn
      }
    }
  }

  dynamic "cpu_options" {
    for_each = each.value.cpu[*]

    content {
      core_count            = cpu_options.value.cores
      threads_per_core      = cpu_options.value.threads_per_core
      nested_virtualization = cpu_options.value.nested_virtualization ? "enabled" : null
    }
  }

  dynamic "credit_specification" {
    for_each = each.value.cpu_credits[*]

    content {
      cpu_credits = credit_specification.value
    }
  }

  dynamic "placement" {
    for_each = each.value.placement[*]

    content {
      group_name = placement.value.group_name
      tenancy    = placement.value.tenancy
    }
  }

  dynamic "tag_specifications" {
    for_each = toset(["instance", "volume", "network-interface"])

    content {
      resource_type = tag_specifications.value
      tags          = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
    }
  }
}

resource "aws_eks_node_group" "this" {
  for_each = local.node_groups

  cluster_name         = aws_eks_cluster.this.name
  node_group_name      = each.key
  node_role_arn        = local.node_role_arn
  subnet_ids           = each.value.subnet_ids == null ? var.subnet_ids : each.value.subnet_ids
  ami_type             = each.value.image_id != null ? null : each.value.ami_type != null ? each.value.ami_type : each.value.arm ? "AL2023_ARM_64_STANDARD" : "AL2023_x86_64_STANDARD"
  capacity_type        = each.value.spot ? "SPOT" : "ON_DEMAND"
  instance_types       = length(each.value.instance_types) == 1 ? null : each.value.instance_types
  version              = each.value.image_id != null ? null : var.kubernetes_version
  release_version      = each.value.newest_image ? data.aws_ssm_parameter.node_release[each.key].insecure_value : each.value.release_version
  force_update_version = each.value.force_update
  labels               = each.value.labels
  tags                 = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  launch_template {
    id      = aws_launch_template.node[each.key].id
    version = tostring(aws_launch_template.node[each.key].latest_version)
  }

  scaling_config {
    min_size     = each.value.min_size
    max_size     = each.value.max_size
    desired_size = each.value.desired_size == null ? each.value.min_size : each.value.desired_size
  }

  update_config {
    max_unavailable            = each.value.update_count
    max_unavailable_percentage = each.value.update_count == null ? each.value.update_percent : null
    update_strategy            = each.value.update_strategy
  }

  node_repair_config {
    enabled                                 = each.value.repair
    max_parallel_nodes_repaired_count       = each.value.repair_settings.parallel_count
    max_parallel_nodes_repaired_percentage  = each.value.repair_settings.parallel_percent
    max_unhealthy_node_threshold_count      = each.value.repair_settings.stop_above_count
    max_unhealthy_node_threshold_percentage = each.value.repair_settings.stop_above_percent

    dynamic "node_repair_config_overrides" {
      for_each = each.value.repair_settings.rules

      content {
        node_monitoring_condition = node_repair_config_overrides.value.condition
        node_unhealthy_reason     = node_repair_config_overrides.value.reason
        min_repair_wait_time_mins = node_repair_config_overrides.value.wait_minutes
        repair_action             = node_repair_config_overrides.value.action
      }
    }
  }

  dynamic "taint" {
    for_each = each.value.taints

    content {
      key    = taint.value.key
      value  = taint.value.value
      effect = taint.value.effect
    }
  }

  dynamic "warm_pool_config" {
    for_each = each.value.warm_pool[*]

    content {
      pool_state                  = warm_pool_config.value.state
      min_size                    = warm_pool_config.value.min_size
      max_group_prepared_capacity = warm_pool_config.value.max_prepared
      reuse_on_scale_in           = warm_pool_config.value.reuse
    }
  }

  depends_on = [module.node_role, aws_eks_addon.first]

  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }
}

resource "aws_eks_fargate_profile" "this" {
  for_each = var.fargate_profiles

  cluster_name           = aws_eks_cluster.this.name
  fargate_profile_name   = each.key
  pod_execution_role_arn = module.fargate_role[0].arn
  subnet_ids             = each.value.subnet_ids == null ? var.subnet_ids : each.value.subnet_ids
  tags                   = local.tags

  dynamic "selector" {
    for_each = each.value.selectors

    content {
      namespace = selector.value.namespace
      labels    = selector.value.labels
    }
  }

  depends_on = [module.fargate_role]
}
