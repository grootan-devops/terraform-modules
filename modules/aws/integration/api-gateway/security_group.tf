# One security group per created VPC link. Terraform removes the AWS default allow-all egress rule,
# and no ingress rule exists, so the group denies everything not listed in egress_rules.
# name_prefix, not name: create_before_destroy needs the replacement group to have a different name
# from the old one, or CreateSecurityGroup fails with InvalidGroup.Duplicate. The Name tag keeps the
# rendered name.
resource "aws_security_group" "vpc_link" {
  for_each = local.created_vpc_links

  name_prefix = "${local.rendered_name}-vpc-link-${each.key}-"
  description = "API Gateway VPC link ${each.key} of ${local.rendered_name}: egress to listed target security groups only"
  vpc_id      = each.value.network.vpc_id

  tags = merge(local.tags, { Name = "${local.rendered_name}-vpc-link-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "vpc_link" {
  for_each = local.vpc_link_egress_rules

  security_group_id            = aws_security_group.vpc_link[each.value.vpc_link].id
  description                  = "To ${each.value.security_group_id} on ${each.value.protocol}/${each.value.port}"
  referenced_security_group_id = each.value.security_group_id
  ip_protocol                  = each.value.protocol
  from_port                    = each.value.port
  to_port                      = each.value.port

  tags = merge(local.tags, { Name = "${local.rendered_name}-vpc-link-${replace(each.key, "/", "-")}" })
}
