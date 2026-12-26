output "database_password_secret_arn" {
  description = "Secret with the password of the main user. Store the value before you apply the data stack."
  type        = string
  value       = module.database_password.arn
}

output "app_settings_secret_arn" {
  description = "Secret with the settings of the app. Store the value before you apply the app stack."
  type        = string
  value       = module.app_settings.arn
}

output "key_arn" {
  description = "KMS key of the secrets."
  type        = string
  value       = module.key.arn
}
