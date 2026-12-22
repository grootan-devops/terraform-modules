resource "aws_ec2_transit_gateway_route_table_propagation" "this" {
  for_each = local.propagations

  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.this[each.value.attachment].id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id

  lifecycle {
    precondition {
      condition     = contains(keys(var.route_tables), each.value.route_table)
      error_message = "vpc_attachments.${each.value.attachment}.propagate_to lists \"${each.value.route_table}\", which is not a key of route_tables. Keys: ${join(", ", keys(var.route_tables))}."
    }
  }
}
