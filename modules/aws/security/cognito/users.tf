resource "aws_cognito_user_group" "this" {
  for_each = var.groups

  user_pool_id = aws_cognito_user_pool.this.id
  name         = each.key
  description  = each.value.description
  precedence   = each.value.precedence
  role_arn     = each.value.role == null ? null : aws_iam_role.this["group-${each.key}"].arn
}

resource "aws_cognito_user" "this" {
  for_each = var.users

  user_pool_id             = aws_cognito_user_pool.this.id
  username                 = each.value.email
  enabled                  = each.value.enabled
  attributes               = merge(each.value.attributes, { email = each.value.email, email_verified = "true" })
  desired_delivery_mediums = ["EMAIL"]
  message_action           = each.value.invitation ? null : "SUPPRESS"

  depends_on = [aws_lambda_permission.trigger]
}

resource "aws_cognito_user_in_group" "this" {
  for_each = local.memberships

  user_pool_id = aws_cognito_user_pool.this.id
  username     = aws_cognito_user.this[each.value.user].username
  group_name   = aws_cognito_user_group.this[each.value.group].name
}
