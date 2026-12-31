resource "aws_subnet" "this" {
  for_each = local.subnets

  vpc_id                                         = aws_vpc.this.id
  availability_zone                              = each.value.zone
  cidr_block                                     = each.value.cidr_block
  ipv6_cidr_block                                = each.value.ipv6_subnet_number == null ? null : cidrsubnet(aws_vpc.this.ipv6_cidr_block, 64 - local.ipv6_prefix_length, each.value.ipv6_subnet_number)
  map_public_ip_on_launch                        = each.value.assign_public_ipv4
  assign_ipv6_address_on_creation                = each.value.assign_ipv6
  private_dns_hostname_type_on_launch            = each.value.resource_name_dns ? "resource-name" : "ip-name"
  enable_resource_name_dns_a_record_on_launch    = each.value.resource_name_dns
  enable_resource_name_dns_aaaa_record_on_launch = each.value.resource_name_dns && each.value.ipv6_subnet_number != null
  tags                                           = merge(var.tags, each.value.tags, local.governance_tags, { Name = "${local.rendered_name}-${each.value.tier}-${each.value.zone}" })

  depends_on = [aws_vpc_ipv4_cidr_block_association.this]
}

resource "aws_ec2_subnet_cidr_reservation" "this" {
  for_each = local.cidr_reservations

  subnet_id        = aws_subnet.this[each.value.subnet].id
  cidr_block       = each.value.cidr_block
  reservation_type = each.value.type
  description      = each.value.description
}
