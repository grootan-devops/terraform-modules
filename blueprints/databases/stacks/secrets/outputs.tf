output "main_user_secret_arns" {
  description = "postgres and documents to the secret of the main user. Store both values before you apply the servers stack."
  type        = map(string)
  value       = { for word, secret in module.main_user : word => secret.arn }
}
