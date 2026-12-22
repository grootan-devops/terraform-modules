# Every launch-time value is set explicitly (IMDS, encryption, public IP), because launch template values
# outrank the account defaults and the AMI settings. A change creates a new numbered version, which
# becomes the default version and starts an instance refresh on the group.
resource "aws_launch_template" "this" {
  name                   = local.rendered_name
  description            = local.rendered_name
  update_default_version = true

  image_id      = local.resolved_ami_id
  instance_type = var.instance.types[0]
  key_name      = var.instance.key_name
  user_data     = var.instance.user_data == null ? null : base64encode(var.instance.user_data)
  ebs_optimized = var.instance.ebs_optimized == null ? null : tostring(var.instance.ebs_optimized)

  iam_instance_profile {
    arn = aws_iam_instance_profile.this.arn
  }

  metadata_options {
    http_tokens                 = "required"
    http_endpoint               = var.metadata.http_endpoint
    http_put_response_hop_limit = var.metadata.hop_limit
    instance_metadata_tags      = var.metadata.instance_tags
  }

  monitoring {
    enabled = var.instance.detailed_monitoring
  }

  dynamic "credit_specification" {
    for_each = var.instance.cpu_credits == null ? [] : [var.instance.cpu_credits]

    content {
      cpu_credits = credit_specification.value
    }
  }

  # One interface carries the security groups; the group picks the subnet. Explicit false overrides a
  # subnet that maps public IPs on launch.
  network_interfaces {
    device_index                = 0
    delete_on_termination       = "true"
    associate_public_ip_address = tostring(var.network.associate_public_ip_address)
    security_groups             = local.security_group_ids
  }

  block_device_mappings {
    device_name = local.root_device_name

    ebs {
      encrypted             = "true"
      kms_key_id            = var.kms_key_arn
      delete_on_termination = "true"
      volume_size           = var.root_volume.size
      volume_type           = var.root_volume.type
      iops                  = var.root_volume.iops
      throughput            = var.root_volume.throughput
    }
  }

  dynamic "block_device_mappings" {
    for_each = var.data_volumes

    content {
      device_name = block_device_mappings.value.device_name

      ebs {
        encrypted             = "true"
        kms_key_id            = var.kms_key_arn
        delete_on_termination = tostring(block_device_mappings.value.delete_on_termination)
        volume_size           = block_device_mappings.value.size
        volume_type           = block_device_mappings.value.type
        iops                  = block_device_mappings.value.iops
        throughput            = block_device_mappings.value.throughput
      }
    }
  }

  # Provider default_tags do not reach launch-time resources, so instances, volumes and network
  # interfaces are tagged here. Only volumes carry the Backup selection tag.
  tag_specifications {
    resource_type = "instance"
    tags          = local.tags
  }

  tag_specifications {
    resource_type = "volume"
    tags          = local.volume_tags
  }

  tag_specifications {
    resource_type = "network-interface"
    tags          = local.tags
  }

  tags = local.tags
}
