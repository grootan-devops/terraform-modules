resource "aws_iam_account_alias" "this" {
  count = var.account_alias.enabled ? 1 : 0

  account_alias = local.account_alias
}

resource "aws_iam_account_password_policy" "this" {
  count = var.password_policy.enabled ? 1 : 0

  minimum_password_length        = var.password_policy.minimum_length
  require_lowercase_characters   = var.password_policy.require_lowercase
  require_uppercase_characters   = var.password_policy.require_uppercase
  require_numbers                = var.password_policy.require_numbers
  require_symbols                = var.password_policy.require_symbols
  password_reuse_prevention      = var.password_policy.reuse_prevention
  max_password_age               = coalesce(var.password_policy.max_age_days, 0)
  hard_expiry                    = var.password_policy.admin_reset_when_expired
  allow_users_to_change_password = var.password_policy.users_can_change
}

resource "aws_iam_security_token_service_preferences" "this" {
  count = var.sts_token_version != null ? 1 : 0

  global_endpoint_token_version = var.sts_token_version
}

resource "aws_iam_outbound_web_identity_federation" "this" {
  count = var.outbound_federation_enabled ? 1 : 0
}
