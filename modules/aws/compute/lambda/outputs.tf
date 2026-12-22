output "id" {
  description = "Function ID (the function name)."
  value       = aws_lambda_function.this.id
}

output "arn" {
  description = "Unqualified function ARN."
  value       = aws_lambda_function.this.arn
}

output "name" {
  description = "Function name <application>-<environment>-<name>."
  value       = aws_lambda_function.this.function_name
}

output "role_arn" {
  description = "Execution role ARN. Pass it to integration/dlq and integration/sqs producers or event_sources, security/secrets-manager reader_role_arns, compute/ecr pull_principal_arns and storage/efs client_role_arns."
  value       = module.role.arn
}

output "role_name" {
  description = "Execution role name <application>-<environment>-<name>-exec (hash-truncated above 64 characters)."
  value       = module.role.name
}

output "invoke_arn" {
  description = "API Gateway invoke ARN of the stable target: the alias when alias.create, else the function. The invokers permissions use the same qualifier."
  value       = var.alias.create ? one(aws_lambda_alias.this[*].invoke_arn) : aws_lambda_function.this.invoke_arn
}

output "qualified_arn" {
  description = "ARN of the latest published version. Changes on every code or configuration change; use alias_arn for stable references."
  value       = aws_lambda_function.this.qualified_arn
}

output "alias_arn" {
  description = "Alias ARN. Null when alias.create = false."
  value       = one(aws_lambda_alias.this[*].arn)
}

output "version" {
  description = "Latest published version number."
  value       = aws_lambda_function.this.version
}

output "function_url" {
  description = "HTTPS function URL. Null when function_url.create = false."
  value       = one(aws_lambda_function_url.this[*].function_url)
}

output "log_group_name" {
  description = "Log group name /aws/lambda/<function name>."
  value       = module.log_group.name
}

output "log_group_arn" {
  description = "Log group ARN without the :* suffix."
  value       = module.log_group.arn
}

output "security_group_id" {
  description = "ID of the module-owned security group. Null without network."
  value       = one(aws_security_group.this[*].id)
}

output "event_source_mapping_arns" {
  description = "Map of event_sources key to event source mapping ARN. Empty when there are none."
  value       = { for key, mapping in aws_lambda_event_source_mapping.this : key => mapping.arn }
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN, read back by the inline key check."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}
