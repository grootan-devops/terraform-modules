module "management_account_settings" {
  source = "../account-settings/iam"
  count  = var.management_account_settings != null ? 1 : 0

  application = var.application
  environment = var.environment
  name        = var.name

  account_alias               = var.management_account_settings.account_alias
  password_policy             = var.management_account_settings.password_policy
  sts_token_version           = var.management_account_settings.sts_token_version
  outbound_federation_enabled = var.management_account_settings.outbound_federation_enabled
}
