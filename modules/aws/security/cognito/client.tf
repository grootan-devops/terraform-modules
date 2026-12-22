resource "aws_cognito_user_pool_client" "this" {
  for_each = var.clients

  name         = "${local.rendered_name}-${each.key}"
  user_pool_id = aws_cognito_user_pool.this.id

  generate_secret               = each.value.generate_secret
  explicit_auth_flows           = each.value.explicit_auth_flows
  prevent_user_existence_errors = each.value.prevent_user_existence_errors
  enable_token_revocation       = true

  read_attributes  = coalesce(each.value.read_attributes, local.read_attributes)
  write_attributes = coalesce(each.value.write_attributes, local.write_attributes)

  access_token_validity  = each.value.access_token_validity_minutes
  id_token_validity      = each.value.id_token_validity_minutes
  refresh_token_validity = each.value.refresh_token_validity_days

  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }

  callback_urls                        = length(each.value.callback_urls) > 0 ? each.value.callback_urls : null
  logout_urls                          = length(each.value.logout_urls) > 0 ? each.value.logout_urls : null
  supported_identity_providers         = each.value.supported_identity_providers
  allowed_oauth_flows_user_pool_client = each.value.oauth != null
  allowed_oauth_flows                  = each.value.oauth != null ? each.value.oauth.flows : null
  allowed_oauth_scopes                 = each.value.oauth != null ? each.value.oauth.scopes : null
}

resource "aws_cognito_user_group" "this" {
  for_each = var.groups

  name         = each.key
  description  = each.value.description
  precedence   = each.value.precedence
  role_arn     = each.value.role_arn
  user_pool_id = aws_cognito_user_pool.this.id
}
