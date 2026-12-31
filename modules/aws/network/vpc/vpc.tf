resource "aws_vpc" "this" {
  cidr_block                           = var.cidr_block
  ipv4_ipam_pool_id                    = try(var.ipam.pool_id, null)
  assign_generated_ipv6_cidr_block     = var.ipv6.enabled && var.ipv6.ipam_pool_id == null ? true : null
  ipv6_ipam_pool_id                    = var.ipv6.ipam_pool_id
  ipv6_cidr_block                      = var.ipv6.cidr_block
  enable_dns_support                   = true
  enable_dns_hostnames                 = true
  enable_network_address_usage_metrics = var.alarms.create && length(setsubtract(["address_usage", "peered_address_usage"], var.alarms.disabled)) > 0
  tags                                 = local.tags

  lifecycle {
    precondition {
      condition     = length(setsubtract(local.availability_zones, data.aws_availability_zones.this.names)) == 0
      error_message = "subnets has zones that this account does not have in ${local.region}: ${join(", ", setsubtract(local.availability_zones, data.aws_availability_zones.this.names))}. Allowed: ${join(", ", data.aws_availability_zones.this.names)}."
    }
  }
}

resource "aws_vpc_ipv4_cidr_block_association" "this" {
  for_each = toset(var.secondary_cidr_blocks)

  vpc_id            = aws_vpc.this.id
  cidr_block        = each.value
  ipv4_ipam_pool_id = try(var.ipam.secondary_pool_id, null)
}

resource "aws_default_security_group" "this" {
  vpc_id  = aws_vpc.this.id
  ingress = []
  egress  = []
  tags    = merge(local.tags, { Name = "${local.rendered_name}-default-unused" })
}

resource "aws_default_network_acl" "this" {
  default_network_acl_id = aws_vpc.this.default_network_acl_id
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-default-unused" })
}

resource "aws_default_route_table" "this" {
  default_route_table_id = aws_vpc.this.default_route_table_id
  route                  = []
  tags                   = merge(local.tags, { Name = "${local.rendered_name}-default-unused" })
}
