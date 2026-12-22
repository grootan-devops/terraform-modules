resource "aws_cognito_user_pool_domain" "this" {
  for_each = var.domain == null ? {} : { this = var.domain }

  domain          = each.value.name
  user_pool_id    = aws_cognito_user_pool.this.id
  certificate_arn = each.value.certificate_arn
}
