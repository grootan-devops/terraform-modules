resource "aws_ec2_client_vpn_authorization_rule" "this" {
  for_each = var.authorization_rules

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  target_network_cidr    = each.value.cidr
  access_group_id        = each.value.group_id
  authorize_all_groups   = each.value.all_users ? true : null
  description            = each.value.description
}
