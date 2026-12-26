module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "secrets"
  deletion_window_in_days = var.recovery_window_in_days
}

module "database_password" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "database-main-user"
  description             = "Password of the main user of the database, as {\"username\": \"dbadmin\", \"password\": \"...\"}."
  kms_key_arn             = module.key.arn
  recovery_window_in_days = var.recovery_window_in_days
  alerts                  = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}

module "app_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "app-settings"
  description             = "Keys and logins that the app reads, as JSON."
  kms_key_arn             = module.key.arn
  recovery_window_in_days = var.recovery_window_in_days
  alerts                  = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}
