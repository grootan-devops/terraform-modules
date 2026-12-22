resource "aws_ec2_client_vpn_route" "this" {
  for_each = var.routes

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  destination_cidr_block = each.value.destination_cidr
  target_vpc_subnet_id   = each.value.target_subnet_id
  description            = each.value.description

  depends_on = [aws_ec2_client_vpn_network_association.this]

  lifecycle {
    precondition {
      condition     = contains(var.subnet_ids, each.value.target_subnet_id)
      error_message = "routes.${each.key} target_subnet_id ${each.value.target_subnet_id} is not in subnet_ids. Associate the subnet first."
    }
  }
}
