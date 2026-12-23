resource "aws_vpc_ipam_pool" "top" {
  for_each = local.top_pools

  ipam_scope_id                     = local.scope_ids[local.pool_settings[each.key].scope]
  address_family                    = local.pool_settings[each.key].address_family
  locale                            = local.pool_settings[each.key].locale
  description                       = each.value.description
  auto_import                       = each.value.allocation_rules.auto_import
  allocation_min_netmask_length     = each.value.allocation_rules.min_netmask_length
  allocation_default_netmask_length = each.value.allocation_rules.default_netmask_length
  allocation_max_netmask_length     = each.value.allocation_rules.max_netmask_length
  allocation_resource_tags          = each.value.allocation_rules.required_tags
  aws_service                       = local.pool_settings[each.key].aws_service
  public_ip_source                  = each.value.amazon_netmask_length != null ? "amazon" : null
  publicly_advertisable             = local.pool_settings[each.key].publicly_advertisable
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_vpc_ipam_pool_cidr" "top" {
  for_each = { for key, range in local.provisioned_ranges : key => range if contains(keys(local.top_pools), range.pool) }

  ipam_pool_id   = aws_vpc_ipam_pool.top[each.value.pool].id
  cidr           = each.value.cidr
  netmask_length = each.value.netmask_length
}

resource "aws_vpc_ipam_pool" "second" {
  for_each = local.second_level_pools

  ipam_scope_id                     = local.scope_ids[local.pool_settings[each.key].scope]
  source_ipam_pool_id               = aws_vpc_ipam_pool.top[each.value.parent].id
  address_family                    = local.pool_settings[each.key].address_family
  locale                            = local.pool_settings[each.key].locale
  description                       = each.value.description
  auto_import                       = each.value.allocation_rules.auto_import
  allocation_min_netmask_length     = each.value.allocation_rules.min_netmask_length
  allocation_default_netmask_length = each.value.allocation_rules.default_netmask_length
  allocation_max_netmask_length     = each.value.allocation_rules.max_netmask_length
  allocation_resource_tags          = each.value.allocation_rules.required_tags
  aws_service                       = local.pool_settings[each.key].aws_service
  publicly_advertisable             = local.pool_settings[each.key].publicly_advertisable
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_vpc_ipam_pool_cidr" "second" {
  for_each = { for key, range in local.provisioned_ranges : key => range if contains(keys(local.second_level_pools), range.pool) }

  ipam_pool_id   = aws_vpc_ipam_pool.second[each.value.pool].id
  cidr           = each.value.cidr
  netmask_length = each.value.netmask_length

  depends_on = [aws_vpc_ipam_pool_cidr.top]
}

resource "aws_vpc_ipam_pool" "third" {
  for_each = local.third_level_pools

  ipam_scope_id                     = local.scope_ids[local.pool_settings[each.key].scope]
  source_ipam_pool_id               = aws_vpc_ipam_pool.second[each.value.parent].id
  address_family                    = local.pool_settings[each.key].address_family
  locale                            = local.pool_settings[each.key].locale
  description                       = each.value.description
  auto_import                       = each.value.allocation_rules.auto_import
  allocation_min_netmask_length     = each.value.allocation_rules.min_netmask_length
  allocation_default_netmask_length = each.value.allocation_rules.default_netmask_length
  allocation_max_netmask_length     = each.value.allocation_rules.max_netmask_length
  allocation_resource_tags          = each.value.allocation_rules.required_tags
  aws_service                       = local.pool_settings[each.key].aws_service
  publicly_advertisable             = local.pool_settings[each.key].publicly_advertisable
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}

resource "aws_vpc_ipam_pool_cidr" "third" {
  for_each = { for key, range in local.provisioned_ranges : key => range if contains(keys(local.third_level_pools), range.pool) }

  ipam_pool_id   = aws_vpc_ipam_pool.third[each.value.pool].id
  cidr           = each.value.cidr
  netmask_length = each.value.netmask_length

  depends_on = [aws_vpc_ipam_pool_cidr.second]
}

resource "aws_vpc_ipam_pool_cidr_allocation" "this" {
  for_each = var.enabled ? var.reservations : {}

  region       = local.pool_settings[each.value.pool].locale
  ipam_pool_id = local.pool_ids[each.value.pool]
  cidr         = each.value.cidr
  description  = each.value.description
  tags         = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  depends_on = [aws_vpc_ipam_pool_cidr.top, aws_vpc_ipam_pool_cidr.second, aws_vpc_ipam_pool_cidr.third]
}
