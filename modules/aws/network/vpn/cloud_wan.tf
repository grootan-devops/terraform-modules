resource "aws_networkmanager_site_to_site_vpn_attachment" "this" {
  for_each = var.target.type == "cloud_wan" ? var.connections : {}

  core_network_id    = var.target.core_network_id
  vpn_connection_arn = local.connection_arns[each.key]
  tags               = local.connection_tags[each.key]
}
