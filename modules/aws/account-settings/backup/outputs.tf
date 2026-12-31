output "id" {
  description = "ID of the account that has these settings."
  type        = string
  value       = data.aws_caller_identity.current.account_id
}

output "services" {
  description = "Names of the services that AWS Backup may back up in this Region."
  type        = list(string)
  value       = [for name, on in aws_backup_region_settings.this.resource_type_opt_in_preference : name if on]
}
