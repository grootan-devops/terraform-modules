output "instance_arn" {
  description = "ARN of the Identity Center instance. For AWS services that connect to it, such as Amazon Redshift."
  type        = string
  value       = local.instance_arn
}

output "identity_store_id" {
  description = "ID of the identity store (d-...), which holds the users and groups."
  type        = string
  value       = local.identity_store_id
}

output "group_ids" {
  description = "ID of each group, by name: the ones created here and the ones looked up."
  type        = map(string)
  value       = local.principal_ids.GROUP
}

output "permission_set_arns" {
  description = "ARN of each permission set, by name: the ones created here and the ones looked up."
  type        = map(string)
  value       = local.permission_set_arns
}

output "application_arns" {
  description = "ARN of each application, by label. For access_scopes of another application."
  type        = map(string)
  value       = { for key, application in aws_ssoadmin_application.this : key => application.arn }
}

output "trusted_token_issuer_arns" {
  description = "ARN of each trusted token issuer, by label. For the grant of an application."
  type        = map(string)
  value       = { for key, issuer in aws_ssoadmin_trusted_token_issuer.this : key => issuer.arn }
}

output "log_group_name" {
  description = "Log group of the module. Null while sync_error_logs.create is false."
  type        = string
  value       = one(module.log_group[*].name)
}
