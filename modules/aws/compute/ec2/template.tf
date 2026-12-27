resource "aws_launch_template" "this" {
  for_each = local.group

  name                                 = local.rendered_name
  description                          = "Servers of ${local.rendered_name}"
  update_default_version               = true
  image_id                             = local.image_id
  instance_type                        = var.instance_type
  key_name                             = local.key_name
  user_data                            = var.user_data == null ? null : base64encode(var.user_data)
  instance_initiated_shutdown_behavior = "terminate"
  tags                                 = local.tags

  iam_instance_profile {
    arn = aws_iam_instance_profile.this.arn
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.metadata.hop_limit
    instance_metadata_tags      = var.metadata.tags ? "enabled" : "disabled"
    http_protocol_ipv6          = local.metadata_ipv6
  }

  monitoring {
    enabled = var.detailed_monitoring
  }

  network_interfaces {
    device_index                = 0
    delete_on_termination       = "true"
    associate_public_ip_address = tostring(each.value.public_ips)
    security_groups             = var.security_group_ids
    ipv6_address_count          = try(var.ipv6.addresses, null)
    primary_ipv6                = local.primary_ipv6

    dynamic "connection_tracking_specification" {
      for_each = var.connection_tracking[*]

      content {
        tcp_established_timeout = connection_tracking_specification.value.tcp_established
        udp_stream_timeout      = connection_tracking_specification.value.udp_stream
        udp_timeout             = connection_tracking_specification.value.udp
      }
    }
  }

  placement {
    tenancy = var.placement.tenancy
  }

  block_device_mappings {
    device_name = data.aws_ami.this.root_device_name

    ebs {
      encrypted             = "true"
      kms_key_id            = one(data.aws_kms_key.this[*].arn)
      volume_size           = var.root_disk.size
      volume_type           = var.root_disk.type
      iops                  = var.root_disk.iops
      throughput            = var.root_disk.throughput
      delete_on_termination = "true"
    }
  }

  dynamic "block_device_mappings" {
    for_each = var.data_disks

    content {
      device_name = block_device_mappings.value.device_name

      ebs {
        encrypted                  = "true"
        kms_key_id                 = one(data.aws_kms_key.this[*].arn)
        snapshot_id                = block_device_mappings.value.snapshot_id
        volume_size                = block_device_mappings.value.size
        volume_type                = block_device_mappings.value.type
        iops                       = block_device_mappings.value.iops
        throughput                 = block_device_mappings.value.throughput
        volume_initialization_rate = block_device_mappings.value.initialization_rate
        delete_on_termination      = "true"
      }
    }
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

  dynamic "enclave_options" {
    for_each = var.nitro_enclaves ? [true] : []

    content {
      enabled = enclave_options.value
    }
  }

  dynamic "network_performance_options" {
    for_each = each.value.bandwidth_weighting[*]

    content {
      bandwidth_weighting = network_performance_options.value
    }
  }

  dynamic "license_specification" {
    for_each = each.value.license_arns

    content {
      license_configuration_arn = license_specification.value
    }
  }

  dynamic "credit_specification" {
    for_each = var.cpu_credits[*]

    content {
      cpu_credits = credit_specification.value
    }
  }

  dynamic "tag_specifications" {
    for_each = toset(["instance", "volume", "network-interface"])

    content {
      resource_type = tag_specifications.value
      tags          = local.tags
    }
  }

  depends_on = [module.role, data.aws_ec2_instance_type.this]
}
