resource "aws_apigatewayv2_vpc_link" "this" {
  for_each = local.created_vpc_links

  name               = "${local.rendered_name}-${each.key}"
  subnet_ids         = each.value.network.subnet_ids
  security_group_ids = [aws_security_group.vpc_link[each.key].id]

  tags = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    # Subnets and security groups are immutable on a VPC link; build the new link before removing the old one.
    create_before_destroy = true

    precondition {
      condition     = length(setsubtract(each.value.network.subnet_ids, data.aws_subnets.vpc_link[each.key].ids)) == 0
      error_message = "vpc_links.${each.key} subnets ${jsonencode(setsubtract(each.value.network.subnet_ids, data.aws_subnets.vpc_link[each.key].ids))} were not found in vpc_id ${each.value.network.vpc_id}. Allowed: existing subnets of the link's VPC only."
    }
  }
}
