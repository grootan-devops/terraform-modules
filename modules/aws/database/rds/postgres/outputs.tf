output "id" {
  description = "DbiResourceId of the instance (db-...), used in rds-db:connect IAM ARNs and Performance Insights key policy contexts."
  value       = aws_db_instance.this.resource_id
}

output "arn" {
  description = "DB instance ARN."
  value       = aws_db_instance.this.arn
}

output "name" {
  description = "DB instance identifier: the rendered name, or its 57-character prefix plus a 5-character hash when the rendered name is longer than 63 characters."
  value       = aws_db_instance.this.identifier
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the instance. It encrypts storage, the master user secret, Performance Insights and the log groups."
  value       = aws_db_instance.this.kms_key_id
}

output "role_arn" {
  description = "ARN of the Enhanced Monitoring role. Null when monitoring.enhanced_interval is 0."
  value       = one([for role in module.monitoring_role : role.arn])
}

output "endpoint" {
  description = "Connection endpoint in address:port form."
  value       = aws_db_instance.this.endpoint
}

output "address" {
  description = "Host name of the instance."
  value       = aws_db_instance.this.address
}

output "port" {
  description = "Listener port."
  value       = aws_db_instance.this.port
}

output "master_user_secret_arn" {
  description = "ARN of the Secrets Manager secret that holds the RDS-managed master user credentials (encrypted with kms_key_arn). Readers need secretsmanager:GetSecretValue on it and kms:Decrypt on the key. Null only if the provider returns no secret."
  value       = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}

output "master_username" {
  description = "Master user name. The password is only in the secret named by master_user_secret_arn."
  value       = aws_db_instance.this.username
}

output "db_subnet_group_name" {
  description = "Name of the DB subnet group (<identifier>-sng)."
  value       = aws_db_subnet_group.this.name
}

output "parameter_group_name" {
  description = "Name of the DB parameter group (<identifier>-<family>)."
  value       = aws_db_parameter_group.this.name
}

output "log_group_arns" {
  description = "Map of exported log type to CloudWatch log group ARN (without the :* suffix)."
  value       = { for type, group in module.log_group : type => group.arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarm.alarm_arns
}
