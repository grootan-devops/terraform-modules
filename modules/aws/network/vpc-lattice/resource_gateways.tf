resource "aws_vpclattice_resource_gateway" "this" {
  for_each = var.resource_gateways

  name                           = "${local.rendered_name}-${each.key}"
  vpc_id                         = each.value.vpc_id
  subnet_ids                     = each.value.subnet_ids
  security_group_ids             = each.value.security_group_ids
  ip_address_type                = each.value.ip_address_type
  ipv4_addresses_per_eni         = each.value.ip_address_type == "IPV6" ? null : each.value.ipv4_addresses_per_eni
  resource_config_dns_resolution = each.value.dns_resolution
  tags                           = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
