module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "secrets"
  deletion_window_in_days = var.recovery_window_in_days
}

# Only these two have a main user with a password. All others know only IAM roles.
module "main_user" {
  source   = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/secrets-manager?ref=<version>"
  for_each = setintersection(var.uses, ["postgres", "documents"])

  application             = var.application
  environment             = var.environment
  name                    = "${each.key}-main-user"
  description             = "Password of the main user of ${each.key}, as {\"username\": \"dbadmin\", \"password\": \"...\"}."
  kms_key_arn             = module.key.arn
  recovery_window_in_days = var.recovery_window_in_days
  alerts                  = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}
