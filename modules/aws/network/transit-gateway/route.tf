resource "aws_ec2_transit_gateway_route" "this" {
  for_each = var.routes

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  destination_cidr_block         = each.value.destination_cidr_block
  blackhole                      = each.value.blackhole
  transit_gateway_attachment_id  = each.value.vpc_attachment == null ? null : aws_ec2_transit_gateway_vpc_attachment.this[each.value.vpc_attachment].id

  lifecycle {
    precondition {
      condition     = contains(keys(var.route_tables), each.value.route_table)
      error_message = "routes.${each.key}.route_table \"${each.value.route_table}\" is not a key of route_tables. Keys: ${join(", ", keys(var.route_tables))}."
    }
    precondition {
      condition     = each.value.vpc_attachment == null || contains(keys(var.vpc_attachments), coalesce(each.value.vpc_attachment, "none"))
      error_message = "routes.${each.key}.vpc_attachment \"${coalesce(each.value.vpc_attachment, "none")}\" is not a key of vpc_attachments. Keys: ${join(", ", keys(var.vpc_attachments))}."
    }
  }
}
