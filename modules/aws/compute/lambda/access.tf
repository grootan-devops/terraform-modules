resource "aws_lambda_permission" "invoke" {
  for_each = var.invoke_permissions

  statement_id     = each.key
  action           = "lambda:InvokeFunction"
  function_name    = local.function.function_name
  qualifier        = local.qualifier
  principal        = each.value.principal
  source_arn       = each.value.source_arn
  source_account   = each.value.source_account
  principal_org_id = each.value.organization_id
}

resource "aws_lambda_resource_policy" "this" {
  count = var.resource_policy == null ? 0 : 1

  resource_arn = local.target
  policy       = var.resource_policy
}

resource "aws_lambda_function_url" "this" {
  count = var.function_url == null ? 0 : 1

  function_name      = local.function.function_name
  qualifier          = local.qualifier
  authorization_type = var.function_url.public ? "NONE" : "AWS_IAM"
  invoke_mode        = var.function_url.stream ? "RESPONSE_STREAM" : "BUFFERED"

  dynamic "cors" {
    for_each = var.function_url.cors[*]

    content {
      allow_origins     = cors.value.allow_origins
      allow_methods     = cors.value.allow_methods
      allow_headers     = cors.value.allow_headers
      expose_headers    = cors.value.expose_headers
      allow_credentials = cors.value.allow_credentials
      max_age           = cors.value.max_age
    }
  }
}

resource "aws_lambda_permission" "url" {
  for_each = local.function_url_principals

  statement_id           = "url-${each.key}"
  action                 = "lambda:InvokeFunctionUrl"
  function_name          = local.function.function_name
  qualifier              = local.qualifier
  principal              = each.value
  function_url_auth_type = "AWS_IAM"
}

resource "aws_lambda_permission" "url_invoke" {
  for_each = local.function_url_principals

  statement_id             = "url-invoke-${each.key}"
  action                   = "lambda:InvokeFunction"
  function_name            = local.function.function_name
  qualifier                = local.qualifier
  principal                = each.value
  invoked_via_function_url = true
}
