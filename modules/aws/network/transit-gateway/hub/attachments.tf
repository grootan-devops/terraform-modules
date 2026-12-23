resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "this" {
  for_each = { for key, attachment in var.attachments : key => attachment if attachment.accept && attachment.type == "vpc" }

  transit_gateway_attachment_id                   = each.value.id
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false
  tags                                            = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_ec2_transit_gateway_peering_attachment_accepter" "this" {
  for_each = { for key, attachment in var.attachments : key => attachment if attachment.accept && attachment.type == "peering" }

  transit_gateway_attachment_id = each.value.id
  tags                          = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
