resource "aws_apigatewayv2_integration" "this" {
  for_each = var.integrations

  api_id                 = aws_apigatewayv2_api.this.id
  description            = each.value.description
  integration_type       = local.integration_settings[each.key].type
  integration_subtype    = try(each.value.aws_service.subtype, null)
  integration_uri        = local.integration_settings[each.key].uri
  integration_method     = local.integration_settings[each.key].method
  payload_format_version = local.integration_settings[each.key].payload_format_version
  timeout_milliseconds   = each.value.timeout_milliseconds
  credentials_arn        = local.integration_settings[each.key].credentials_arn
  connection_type        = each.value.vpc_link != null ? "VPC_LINK" : "INTERNET"
  connection_id          = each.value.vpc_link != null ? local.vpc_link_ids[each.value.vpc_link] : null
  request_parameters     = length(each.value.request_parameters) > 0 ? each.value.request_parameters : null

  content_handling_strategy     = try(each.value.websocket.content_handling_strategy, null)
  passthrough_behavior          = try(each.value.websocket.passthrough_behavior, null)
  request_templates             = try(length(each.value.websocket.request_templates) > 0 ? each.value.websocket.request_templates : null, null)
  template_selection_expression = try(each.value.websocket.template_selection_expression, null)

  dynamic "response_parameters" {
    for_each = each.value.response_parameters

    content {
      status_code = response_parameters.key
      mappings    = response_parameters.value
    }
  }

  dynamic "tls_config" {
    for_each = each.value.tls_server_name == null ? [] : [each.value.tls_server_name]

    content {
      server_name_to_verify = tls_config.value
    }
  }

  lifecycle {
    # Routes point at the integration ID; a replacement must exist before the old one goes.
    create_before_destroy = true

    # Evaluated at apply when an ARN is unknown at plan.
    precondition {
      condition     = alltrue([for arn in local.integration_settings[each.key].owned_arns : split(":", arn)[4] == data.aws_caller_identity.current.account_id])
      error_message = "integrations.${each.key} names ARNs outside the caller's account ${data.aws_caller_identity.current.account_id}: ${jsonencode([for arn in local.integration_settings[each.key].owned_arns : arn if split(":", arn)[4] != data.aws_caller_identity.current.account_id])}. Allowed: Lambda functions, load balancer listeners, Cloud Map services and credentials roles (aws_service.credentials_arn, websocket.credentials_arn) in the caller's account."
    }
  }
}
