resource "aws_apigatewayv2_vpc_link" "this" {
  for_each = { for key, link in var.vpc_links : key => link if link.existing == null }

  name               = "${local.rendered_name}-${each.key}"
  subnet_ids         = each.value.subnet_ids
  security_group_ids = each.value.security_group_ids
  tags               = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })

  lifecycle {
    create_before_destroy = true
  }
}
