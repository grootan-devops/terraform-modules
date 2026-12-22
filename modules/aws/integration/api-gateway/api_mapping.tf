resource "aws_apigatewayv2_api_mapping" "this" {
  for_each = local.api_mappings

  api_id          = aws_apigatewayv2_api.this.id
  domain_name     = var.custom_domains[each.value.domain].create ? aws_apigatewayv2_domain_name.this[each.value.domain].domain_name : var.custom_domains[each.value.domain].domain_name
  stage           = aws_apigatewayv2_stage.this[each.value.stage].id
  api_mapping_key = each.value.base_path
}
