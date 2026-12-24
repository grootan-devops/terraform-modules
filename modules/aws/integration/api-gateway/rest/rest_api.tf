resource "aws_api_gateway_rest_api" "this" {
  name                         = local.rendered_name
  description                  = var.description
  body                         = local.body
  put_rest_api_mode            = "overwrite"
  api_key_source               = var.api_key_source
  binary_media_types           = length(var.binary_media_types) == 0 ? null : var.binary_media_types
  minimum_compression_size     = var.compress_above_bytes == null ? "-1" : tostring(var.compress_above_bytes)
  disable_execute_api_endpoint = !local.default_endpoint
  security_policy              = local.security_policy
  endpoint_access_mode         = local.access_mode
  tags                         = local.tags

  endpoint_configuration {
    types            = [var.endpoint.type]
    ip_address_type  = var.endpoint.ip_address_type
    vpc_endpoint_ids = local.is_private ? values(var.endpoint.vpc_endpoints) : null
  }

  lifecycle {
    precondition {
      condition     = alltrue([for route in values(local.routes) : route.kind != "http" ? true : route.http.load_balancer_arn == null ? true : split(":", route.http.load_balancer_arn)[3] == local.region && split(":", route.http.load_balancer_arn)[4] == local.account_id])
      error_message = "Each load_balancer_arn must be in Region ${local.region} and account ${local.account_id}, where the API is."
    }
  }
}

resource "aws_api_gateway_rest_api_policy" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  policy      = replace(local.policy, "\"execute-api:/", "\"${aws_api_gateway_rest_api.this.execution_arn}/")
}
