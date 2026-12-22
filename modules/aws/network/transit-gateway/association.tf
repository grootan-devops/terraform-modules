resource "aws_ec2_transit_gateway_route_table_association" "this" {
  for_each = { for key, attachment in var.vpc_attachments : key => attachment if attachment.route_table != null }

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.this[each.key].id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id

  lifecycle {
    precondition {
      condition     = contains(keys(var.route_tables), each.value.route_table)
      error_message = "vpc_attachments.${each.key}.route_table \"${each.value.route_table}\" is not a key of route_tables. Keys: ${join(", ", keys(var.route_tables))}."
    }
  }
}
