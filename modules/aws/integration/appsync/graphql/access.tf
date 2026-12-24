resource "aws_lambda_permission" "authorizer" {
  count = length(local.authorizer_arns)

  region         = split(":", local.authorizer_arns[0])[3]
  statement_id   = "${local.rendered_name}-graphql-authorizer"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", local.authorizer_arns[0]), 0, 7))
  qualifier      = try(split(":", local.authorizer_arns[0])[7], null)
  principal      = "appsync.amazonaws.com"
  source_arn     = aws_appsync_graphql_api.this.arn
  source_account = data.aws_caller_identity.current.account_id
}

resource "aws_wafv2_web_acl_association" "this" {
  count = var.web_acl == null ? 0 : 1

  resource_arn = aws_appsync_graphql_api.this.arn
  web_acl_arn  = var.web_acl.arn
}
