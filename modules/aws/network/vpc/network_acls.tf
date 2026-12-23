resource "aws_network_acl" "this" {
  for_each = local.network_acl_rules

  vpc_id     = aws_vpc.this.id
  subnet_ids = [for key, subnet in local.subnets : aws_subnet.this[key].id if subnet.tier == each.key]
  ingress    = each.value.ingress
  egress     = each.value.egress
  tags       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
