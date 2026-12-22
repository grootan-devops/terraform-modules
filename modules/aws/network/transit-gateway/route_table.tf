resource "aws_ec2_transit_gateway_route_table" "this" {
  for_each = var.route_tables

  transit_gateway_id = aws_ec2_transit_gateway.this.id

  tags = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.key}" })
}
