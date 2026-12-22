resource "aws_apigatewayv2_api" "this" {
  name                         = local.rendered_name
  protocol_type                = var.api.protocol_type
  description                  = var.api.description
  version                      = var.api.version
  ip_address_type              = var.api.ip_address_type
  disable_execute_api_endpoint = var.api.disable_execute_api_endpoint
  route_selection_expression   = local.is_websocket ? var.api.route_selection_expression : null

  dynamic "cors_configuration" {
    for_each = var.api.cors == null ? [] : [var.api.cors]

    content {
      allow_credentials = cors_configuration.value.allow_credentials
      allow_headers     = length(cors_configuration.value.allow_headers) > 0 ? cors_configuration.value.allow_headers : null
      allow_methods     = length(cors_configuration.value.allow_methods) > 0 ? cors_configuration.value.allow_methods : null
      allow_origins     = cors_configuration.value.allow_origins
      expose_headers    = length(cors_configuration.value.expose_headers) > 0 ? cors_configuration.value.expose_headers : null
      max_age           = cors_configuration.value.max_age
    }
  }

  tags = local.tags
}
