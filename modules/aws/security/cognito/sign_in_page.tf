resource "aws_cognito_user_pool_domain" "this" {
  for_each = local.domains

  user_pool_id          = aws_cognito_user_pool.this.id
  domain                = each.value.domain
  certificate_arn       = each.value.certificate_arn
  managed_login_version = 2
}

resource "aws_cognito_managed_login_branding" "this" {
  for_each = var.domain == null ? {} : local.branded_clients

  user_pool_id                = aws_cognito_user_pool.this.id
  client_id                   = local.client_ids[each.key]
  use_cognito_provided_values = each.value.settings_json == null && length(each.value.images) == 0 ? true : null
  settings                    = each.value.settings_json

  dynamic "asset" {
    for_each = each.value.images

    content {
      category   = asset.value.category
      color_mode = asset.value.color_mode
      extension  = asset.value.extension
      bytes      = asset.value.base64
    }
  }
}
