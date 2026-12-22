resource "aws_globalaccelerator_accelerator" "this" {
  name            = local.rendered_name
  enabled         = var.accelerator.enabled
  ip_address_type = var.accelerator.ip_address_type
  ip_addresses    = length(var.accelerator.ip_addresses) > 0 ? var.accelerator.ip_addresses : null

  attributes {
    flow_logs_enabled   = var.flow_logs.enabled
    flow_logs_s3_bucket = var.flow_logs.enabled ? var.flow_logs.s3_bucket : null
    flow_logs_s3_prefix = var.flow_logs.enabled ? local.flow_logs_prefix : null
  }

  tags = local.tags

  lifecycle {
    # The provider sends Global Accelerator API calls to us-west-2 whatever its Region, but
    # the metrics, and so the alarms this module creates, exist only in us-west-2.
    precondition {
      condition     = data.aws_partition.current.partition == "aws" && data.aws_region.current.region == "us-west-2"
      error_message = "The aws provider passed to this module is in partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region}. Global Accelerator's control plane and metrics are in us-west-2 of the aws partition: pass a provider configured with region = \"us-west-2\" (for example an aliased provider in the providers argument)."
    }
  }
}
