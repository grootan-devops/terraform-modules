resource "aws_apigatewayv2_domain_name" "this" {
  count = local.creates_domain ? 1 : 0

  domain_name  = var.domain.name
  routing_mode = "API_MAPPING_ONLY"
  tags         = merge(local.tags, { Name = var.domain.name })

  domain_name_configuration {
    certificate_arn                        = var.domain.certificate_arn
    ownership_verification_certificate_arn = var.domain.ownership_certificate_arn
    endpoint_type                          = "REGIONAL"
    ip_address_type                        = var.ip_address_type
    security_policy                        = "TLS_1_2"
  }

  dynamic "mutual_tls_authentication" {
    for_each = var.domain.mutual_tls == null ? [] : [var.domain.mutual_tls]

    content {
      truststore_uri     = mutual_tls_authentication.value.truststore_uri
      truststore_version = mutual_tls_authentication.value.truststore_version
    }
  }
}

resource "aws_apigatewayv2_api_mapping" "this" {
  count = var.domain == null ? 0 : 1

  api_id          = aws_apigatewayv2_api.this.id
  stage           = aws_apigatewayv2_stage.this.id
  domain_name     = local.creates_domain ? aws_apigatewayv2_domain_name.this[0].id : var.domain.name
  api_mapping_key = var.domain.base_path
}
