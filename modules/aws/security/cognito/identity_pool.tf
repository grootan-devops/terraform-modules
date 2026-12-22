resource "aws_cognito_identity_pool" "this" {
  for_each = var.identity_pools

  identity_pool_name               = "${local.rendered_name}-${each.key}"
  allow_unauthenticated_identities = each.value.allow_unauthenticated
  allow_classic_flow               = false

  dynamic "cognito_identity_providers" {
    for_each = toset(each.value.client_keys)
    content {
      client_id               = aws_cognito_user_pool_client.this[cognito_identity_providers.value].id
      provider_name           = aws_cognito_user_pool.this.endpoint
      server_side_token_check = false
    }
  }

  tags = local.tags
}

resource "aws_cognito_identity_pool_roles_attachment" "this" {
  for_each = {
    for key, pool in var.identity_pools : key => pool
    if pool.authenticated_role_arn != null || pool.unauthenticated_role_arn != null
  }

  identity_pool_id = aws_cognito_identity_pool.this[each.key].id

  roles = {
    for role, arn in {
      authenticated   = each.value.authenticated_role_arn
      unauthenticated = each.value.unauthenticated_role_arn
    } : role => arn if arn != null
  }
}
