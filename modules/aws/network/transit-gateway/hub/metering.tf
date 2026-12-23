resource "aws_ec2_transit_gateway_metering_policy" "this" {
  count = var.metering.create ? 1 : 0

  transit_gateway_id       = aws_ec2_transit_gateway.this.id
  middlebox_attachment_ids = length(var.metering.middlebox_attachments) > 0 ? [for key in var.metering.middlebox_attachments : local.attachment_ids[key]] : null
  tags                     = local.tags
}

resource "aws_ec2_transit_gateway_metering_policy_entry" "this" {
  for_each = var.metering.create ? var.metering.rules : {}

  transit_gateway_metering_policy_id          = aws_ec2_transit_gateway_metering_policy.this[0].transit_gateway_metering_policy_id
  policy_rule_number                          = each.value.number
  metered_account                             = each.value.charge
  source_transit_gateway_attachment_type      = each.value.source_type
  source_transit_gateway_attachment_id        = each.value.source_attachment == null ? null : local.attachment_ids[each.value.source_attachment]
  source_cidr_block                           = each.value.source_cidr_block
  source_port_range                           = each.value.source_ports
  destination_transit_gateway_attachment_type = each.value.destination_type
  destination_transit_gateway_attachment_id   = each.value.destination_attachment == null ? null : local.attachment_ids[each.value.destination_attachment]
  destination_cidr_block                      = each.value.destination_cidr_block
  destination_port_range                      = each.value.destination_ports
  protocol                                    = each.value.protocol
}
