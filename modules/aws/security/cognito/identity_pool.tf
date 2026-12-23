resource "aws_cognito_identity_pool" "this" {
  count = var.identity_pool == null ? 0 : 1

  identity_pool_name               = local.rendered_name
  allow_unauthenticated_identities = var.identity_pool.guest_role != null
  allow_classic_flow               = false
  tags                             = local.tags

  dynamic "cognito_identity_providers" {
    for_each = var.identity_pool.clients

    content {
      client_id               = local.client_ids[cognito_identity_providers.value]
      provider_name           = aws_cognito_user_pool.this.endpoint
      server_side_token_check = true
    }
  }
}

resource "aws_iam_role" "this" {
  for_each = local.roles

  name                 = local.role_names[each.key]
  description          = "AWS rights of ${each.value.who} of the user pool ${local.rendered_name}."
  permissions_boundary = each.value.permissions_boundary_arn
  tags                 = merge(local.tags, { Name = local.role_names[each.key] })

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = "cognito-identity.amazonaws.com" }
      Action    = concat(["sts:AssumeRoleWithWebIdentity"], each.value.tagged ? ["sts:TagSession"] : [])
      Condition = {
        StringEquals               = { "cognito-identity.amazonaws.com:aud" = aws_cognito_identity_pool.this[0].id }
        "ForAnyValue:StringEquals" = { "cognito-identity.amazonaws.com:amr" = each.value.amr }
      }
    }]
  })
}

resource "aws_iam_role_policy" "this" {
  for_each = local.role_policies

  role   = aws_iam_role.this[each.value.role].name
  name   = each.value.name
  policy = each.value.json
}

resource "aws_iam_role_policy_attachment" "this" {
  for_each = local.role_attachments

  role       = aws_iam_role.this[each.value.role].name
  policy_arn = each.value.arn
}

resource "aws_cognito_identity_pool_roles_attachment" "this" {
  count = var.identity_pool == null ? 0 : 1

  identity_pool_id = aws_cognito_identity_pool.this[0].id

  roles = merge(
    { authenticated = aws_iam_role.this["signed-in"].arn },
    var.identity_pool.guest_role == null ? {} : { unauthenticated = aws_iam_role.this["guest"].arn },
  )

  dynamic "role_mapping" {
    for_each = anytrue([for group in values(var.groups) : group.role != null]) ? var.identity_pool.clients : []

    content {
      identity_provider         = "${aws_cognito_user_pool.this.endpoint}:${local.client_ids[role_mapping.value]}"
      type                      = "Token"
      ambiguous_role_resolution = "AuthenticatedRole"
    }
  }
}

resource "aws_cognito_identity_pool_provider_principal_tag" "this" {
  count = length(try(var.identity_pool.principal_tags, {})) == 0 ? 0 : 1

  identity_pool_id       = aws_cognito_identity_pool.this[0].id
  identity_provider_name = aws_cognito_user_pool.this.endpoint
  principal_tags         = var.identity_pool.principal_tags
  use_defaults           = false
}
