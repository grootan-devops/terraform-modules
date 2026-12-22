resource "aws_appsync_domain_name" "this" {
  for_each = local.custom_domain

  domain_name     = each.value.domain_name
  certificate_arn = each.value.certificate_arn
  description     = each.value.description
}

resource "aws_appsync_domain_name_api_association" "this" {
  for_each = local.custom_domain

  api_id      = aws_appsync_graphql_api.this.id
  domain_name = aws_appsync_domain_name.this[each.key].domain_name
}
