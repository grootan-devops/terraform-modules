resource "aws_api_gateway_account" "this" {
  cloudwatch_role_arn = local.role_arn

  depends_on = [module.role]
}
