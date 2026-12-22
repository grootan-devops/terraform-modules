resource "aws_vpc_dhcp_options" "this" {
  count = var.dhcp_options.create ? 1 : 0

  domain_name          = var.dhcp_options.domain_name
  domain_name_servers  = length(var.dhcp_options.domain_name_servers) > 0 ? var.dhcp_options.domain_name_servers : null
  ntp_servers          = length(var.dhcp_options.ntp_servers) > 0 ? var.dhcp_options.ntp_servers : null
  netbios_name_servers = length(var.dhcp_options.netbios_name_servers) > 0 ? var.dhcp_options.netbios_name_servers : null
  netbios_node_type    = var.dhcp_options.netbios_node_type

  tags = merge(local.tags, { Name = "${local.rendered_name}-dhcp" })
}

resource "aws_vpc_dhcp_options_association" "this" {
  count = var.dhcp_options.create ? 1 : 0

  vpc_id          = aws_vpc.this.id
  dhcp_options_id = aws_vpc_dhcp_options.this[0].id
}
