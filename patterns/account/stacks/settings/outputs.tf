output "account_id" {
  description = "Account that has these settings now."
  type        = string
  value       = data.aws_caller_identity.current.account_id
}

output "data_catalog_ready" {
  description = "The Glue catalog is set up for a data lake."
  type        = bool
  value       = length(module.data_catalog) == 1
}
