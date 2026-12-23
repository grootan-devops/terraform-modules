resource "aws_globalaccelerator_accelerator" "this" {
  name            = local.rendered_name
  enabled         = var.enabled
  ip_address_type = var.ip_address_type
  ip_addresses    = length(var.ip_addresses) > 0 ? var.ip_addresses : null

  attributes {
    flow_logs_enabled   = var.flow_logs != null
    flow_logs_s3_bucket = try(var.flow_logs.s3_bucket, null)
    flow_logs_s3_prefix = try(var.flow_logs.s3_prefix, null)
  }

  tags = local.tags
}
