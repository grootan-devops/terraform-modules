resource "aws_ec2_image_block_public_access" "this" {
  count = var.ami_block_public_access != null ? 1 : 0

  state = var.ami_block_public_access
}

resource "aws_ec2_instance_metadata_defaults" "this" {
  count = var.instance_metadata_defaults != null ? 1 : 0

  http_tokens                 = var.instance_metadata_defaults.http_tokens
  http_put_response_hop_limit = var.instance_metadata_defaults.http_put_response_hop_limit
  http_endpoint               = var.instance_metadata_defaults.http_endpoint
  instance_metadata_tags      = var.instance_metadata_defaults.instance_metadata_tags
}

resource "aws_ec2_serial_console_access" "this" {
  count = var.serial_console_access != null ? 1 : 0

  enabled = var.serial_console_access
}
