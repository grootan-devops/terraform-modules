resource "aws_apigatewayv2_authorizer" "this" {
  for_each = var.authorizers

  api_id          = aws_apigatewayv2_api.this.id
  name            = "${local.rendered_name}-${each.key}"
  authorizer_type = each.value.jwt != null ? "JWT" : "REQUEST"
  identity_sources = (
    each.value.jwt != null ? [each.value.jwt.identity_source] :
    length(each.value.lambda.identity_sources) > 0 ? each.value.lambda.identity_sources : null
  )

  authorizer_uri             = try(each.value.lambda.invoke_arn, null)
  authorizer_credentials_arn = try(each.value.lambda.credentials_arn, null)

  # HTTP Lambda authorizers only. Caching (TTL above 0) needs an identity source, so the TTL defaults to 0 without one.
  authorizer_payload_format_version = each.value.lambda != null && !local.is_websocket ? coalesce(each.value.lambda.payload_format_version, "2.0") : null
  enable_simple_responses           = each.value.lambda != null && !local.is_websocket ? each.value.lambda.simple_responses : null
  authorizer_result_ttl_in_seconds = (
    each.value.lambda != null && !local.is_websocket
    ? coalesce(each.value.lambda.result_ttl_in_seconds, length(each.value.lambda.identity_sources) > 0 ? 300 : 0)
    : null
  )

  dynamic "jwt_configuration" {
    for_each = each.value.jwt == null ? [] : [each.value.jwt]

    content {
      issuer   = jwt_configuration.value.issuer
      audience = jwt_configuration.value.audience
    }
  }

  lifecycle {
    # The module writes the Lambda permission in this account, so the authorizer function must be here
    # too, and so must the credentials role. Evaluated at apply when an ARN is unknown at plan.
    precondition {
      condition     = each.value.lambda == null ? true : split(":", local.lambda_functions["authorizer-${each.key}"])[4] == data.aws_caller_identity.current.account_id
      error_message = "authorizers.${each.key}.lambda.invoke_arn names a function in account ${each.value.lambda == null ? "-" : split(":", local.lambda_functions["authorizer-${each.key}"])[4]}. Allowed: a function in the caller's account ${data.aws_caller_identity.current.account_id}."
    }

    precondition {
      condition     = try(each.value.lambda.credentials_arn, null) == null ? true : split(":", each.value.lambda.credentials_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "authorizers.${each.key}.lambda.credentials_arn ${coalesce(try(each.value.lambda.credentials_arn, null), "-")} is not in the caller's account ${data.aws_caller_identity.current.account_id}. Allowed: a role in the caller's account."
    }
  }
}
