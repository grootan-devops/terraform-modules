resource "aws_ec2_transit_gateway_peering_attachment" "this" {
  for_each = var.peerings

  transit_gateway_id      = aws_ec2_transit_gateway.this.id
  peer_transit_gateway_id = each.value.transit_gateway_id
  peer_region             = each.value.region
  peer_account_id         = each.value.account_id
  tags                    = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
