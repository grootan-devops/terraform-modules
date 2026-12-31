module "security_group" {
  source = "../security-group"
  count  = local.module_security_group ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name
  tags        = var.tags
  vpc_id      = var.vpc_id

  ingress = merge(
    { for key, cidr in var.security_group.allowed_cidr_blocks : "cidr-${key}" => { cidr_ipv4 = cidr, from_port = 443 } },
    { for key, cidr in var.security_group.allowed_ipv6_cidr_blocks : "ipv6-${key}" => { cidr_ipv6 = cidr, from_port = 443 } },
    { for key, id in var.security_group.allowed_security_group_ids : "group-${key}" => { security_group_id = id, from_port = 443 } },
    { for key, id in var.security_group.allowed_prefix_list_ids : "list-${key}" => { prefix_list_id = id, from_port = 443 } },
  )
}
