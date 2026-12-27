resource "aws_network_interface" "this" {
  for_each = local.single

  description         = "First network card of ${local.rendered_name}"
  subnet_id           = each.value.subnet_id
  private_ips         = each.value.private_ip == null ? null : [each.value.private_ip]
  security_groups     = var.security_group_ids
  source_dest_check   = each.value.source_dest_check
  ipv6_address_count  = try(var.ipv6.addresses, null)
  enable_primary_ipv6 = local.primary_ipv6
  tags                = local.tags

  dynamic "connection_tracking_specification" {
    for_each = var.connection_tracking[*]

    content {
      tcp_established_timeout = connection_tracking_specification.value.tcp_established
      udp_stream_timeout      = connection_tracking_specification.value.udp_stream
      udp_timeout             = connection_tracking_specification.value.udp
    }
  }
}

resource "terraform_data" "image" {
  for_each = local.single

  input = local.image_choice
}

resource "aws_instance" "this" {
  for_each = local.single

  ami                                  = local.image_id
  instance_type                        = var.instance_type
  key_name                             = local.key_name
  user_data                            = var.user_data
  user_data_replace_on_change          = each.value.replace_on_user_data
  iam_instance_profile                 = aws_iam_instance_profile.this.name
  monitoring                           = var.detailed_monitoring
  disable_api_termination              = each.value.termination_protection
  disable_api_stop                     = each.value.stop_protection
  instance_initiated_shutdown_behavior = "stop"
  placement_group                      = local.placement_group
  placement_partition_number           = var.placement.partition_number
  tenancy                              = var.placement.tenancy
  tags                                 = local.tags

  primary_network_interface {
    network_interface_id = aws_network_interface.this[each.key].id
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.metadata.hop_limit
    instance_metadata_tags      = var.metadata.tags ? "enabled" : "disabled"
    http_protocol_ipv6          = coalesce(local.metadata_ipv6, "disabled")
  }

  maintenance_options {
    auto_recovery = each.value.recovery ? "default" : "disabled"
  }

  root_block_device {
    encrypted             = true
    kms_key_id            = var.kms_key_arn
    volume_size           = var.root_disk.size
    volume_type           = var.root_disk.type
    iops                  = var.root_disk.iops
    throughput            = var.root_disk.throughput
    delete_on_termination = true
    tags                  = local.tags
  }

  enclave_options {
    enabled = var.nitro_enclaves
  }

  dynamic "cpu_options" {
    for_each = var.cpu_options[*]

    content {
      core_count            = cpu_options.value.cores
      threads_per_core      = cpu_options.value.threads_per_core
      nested_virtualization = local.cpu_switches.nested_virtualization
      amd_sev_snp           = local.cpu_switches.sev_snp
    }
  }

  dynamic "credit_specification" {
    for_each = var.cpu_credits[*]

    content {
      cpu_credits = credit_specification.value
    }
  }

  dynamic "capacity_reservation_specification" {
    for_each = var.capacity_reservation[*]

    content {
      capacity_reservation_target {
        capacity_reservation_id                 = capacity_reservation_specification.value.resource_group_arn == null ? local.reservation_ids[0] : null
        capacity_reservation_resource_group_arn = capacity_reservation_specification.value.resource_group_arn
      }
    }
  }

  depends_on = [module.role, data.aws_ec2_instance_type.this, data.aws_kms_key.this]

  lifecycle {
    ignore_changes       = [ami]
    replace_triggered_by = [terraform_data.image[each.key]]
  }
}

resource "aws_eip" "this" {
  count = var.single == null ? 0 : var.single.elastic_ip == null ? 0 : var.single.elastic_ip.existing == null ? 1 : 0

  domain       = "vpc"
  ipam_pool_id = var.single.elastic_ip.ipam_pool_id
  tags         = local.tags
}

resource "aws_eip_association" "this" {
  count = var.single == null ? 0 : var.single.elastic_ip == null ? 0 : 1

  allocation_id        = var.single.elastic_ip.existing == null ? aws_eip.this[0].allocation_id : var.single.elastic_ip.existing.allocation_id
  network_interface_id = aws_network_interface.this["this"].id

  depends_on = [aws_instance.this]
}

resource "aws_network_interface" "extra" {
  for_each = local.network_cards

  description       = "Network card ${each.key} of ${local.rendered_name}"
  subnet_id         = each.value.subnet_id
  private_ips       = each.value.private_ip == null ? null : [each.value.private_ip]
  security_groups   = each.value.security_group_ids
  source_dest_check = var.single.source_dest_check
  tags              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_network_interface_attachment" "extra" {
  for_each = local.network_cards

  instance_id          = aws_instance.this["this"].id
  network_interface_id = aws_network_interface.extra[each.key].id
  device_index         = each.value.index
}

resource "aws_lb_target_group_attachment" "this" {
  for_each = var.single == null ? {} : var.target_group_arns

  target_group_arn = each.value
  target_id        = aws_instance.this["this"].id
}
