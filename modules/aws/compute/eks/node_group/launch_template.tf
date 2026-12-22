resource "aws_launch_template" "this" {
  name_prefix            = "${local.rendered_name}-"
  description            = "Node template for EKS node group ${local.rendered_name}. Encrypted root volume, IMDSv2 required."
  update_default_version = true
  user_data              = var.compute.user_data == null ? null : base64encode(var.compute.user_data)

  block_device_mappings {
    device_name = var.storage.root_device_name

    ebs {
      volume_size           = var.storage.root_volume_size
      volume_type           = var.storage.root_volume_type
      encrypted             = true
      kms_key_id            = data.aws_kms_key.this.arn
      delete_on_termination = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = var.metadata.hop_limit
    instance_metadata_tags      = "disabled"
  }

  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.tags, { Name = local.rendered_name })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.tags, { Name = local.rendered_name })
  }

  tags = merge(local.tags, { Name = "${local.rendered_name}-lt" })
}
