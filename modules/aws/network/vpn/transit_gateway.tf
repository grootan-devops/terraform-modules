resource "aws_vpn_concentrator" "this" {
  count = var.target.type == "vpn_concentrator" ? 1 : 0

  type               = "ipsec.1"
  transit_gateway_id = var.target.transit_gateway_id
  tags               = local.tags
}

resource "terraform_data" "transit_gateway" {
  count = var.target.type == "transit_gateway" ? 1 : 0

  input = var.target.transit_gateway_id
}

data "aws_ec2_transit_gateway_vpn_attachment" "this" {
  for_each = var.target.type == "transit_gateway" ? var.connections : {}

  transit_gateway_id = terraform_data.transit_gateway[0].output
  vpn_connection_id  = local.connection_ids[each.key]
}

resource "aws_ec2_tag" "attachment_name" {
  for_each = local.transit_gateway_attachments

  resource_id = each.value.id
  key         = "Name"
  value       = each.value.name
}
