resource "aws_vpc_dhcp_options" "this" {
  count = var.dhcp_options == null ? 0 : 1

  domain_name                       = var.dhcp_options.domain_name
  domain_name_servers               = var.dhcp_options.domain_name_servers
  ntp_servers                       = var.dhcp_options.ntp_servers
  ipv6_address_preferred_lease_time = var.dhcp_options.ipv6_address_preferred_lease_time
  tags                              = local.tags
}

resource "aws_vpc_dhcp_options_association" "this" {
  count = var.dhcp_options == null ? 0 : 1

  vpc_id          = aws_vpc.this.id
  dhcp_options_id = aws_vpc_dhcp_options.this[0].id
}
