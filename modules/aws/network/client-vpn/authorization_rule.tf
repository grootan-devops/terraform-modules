resource "aws_ec2_client_vpn_authorization_rule" "this" {
  for_each = var.authorization_rules

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  target_network_cidr    = each.value.target_cidr
  access_group_id        = each.value.access_group_id
  authorize_all_groups   = each.value.access_group_id == null
  description            = each.value.description

  depends_on = [aws_ec2_client_vpn_network_association.this]
}
