output "id" {
  description = "Name of the proxy, which is its ID in the AWS CLI and in Terraform."
  type        = string
  value       = aws_db_proxy.this.name
}

output "arn" {
  description = "ARN of the proxy."
  type        = string
  value       = aws_db_proxy.this.arn
}

output "resource_id" {
  description = "ID that starts with prx-, for the permission rds-db:connect in a policy of yours."
  type        = string
  value       = local.resource_id
}

output "endpoint" {
  description = "Host name for reading and writing. Pass it to the environment variables of the app, for example in compute/lambda. It is ready when the database is registered."
  type        = string
  value       = aws_db_proxy.this.endpoint
  depends_on  = [aws_db_proxy_target.this, aws_db_proxy_default_target_group.this]
}

output "endpoints" {
  description = "Label to host name of each entry in endpoints. Pass one to the environment variables of the app."
  type        = map(string)
  value       = { for key, endpoint in aws_db_proxy_endpoint.this : key => endpoint.endpoint }
}

output "port" {
  description = "Port of the proxy: 3306 for MySQL and MariaDB, 5432 for PostgreSQL, 1433 for SQL Server, also when the database has another one. Pass it to the rules in network/security-group."
  type        = number
  value       = local.engine.port
}

output "role_arn" {
  description = "Role that the proxy uses to log in. Pass it to reader_arns of security/secrets-manager when a secret has its own policy."
  type        = string
  value       = local.role_arn
}

output "connect_policy_json" {
  description = "IAM policy to log in to the proxy as any of its IAM users. For inline_policies of security/iam/role. Null when no user logs in with IAM."
  type        = string
  value       = length(local.connect_users) > 0 ? jsonencode({ Version = "2012-10-17", Statement = [{ Sid = "LogInToProxy", Effect = "Allow", Action = ["rds-db:connect"], Resource = [for user in sort(local.connect_users) : "${local.user_arn_prefix}${local.resource_id}/${user}"] }] }) : null
}

output "user_connect_policy_json" {
  description = "Database user to an IAM policy for this user only, so that each app gets just its own. For inline_policies of security/iam/role."
  type        = map(string)
  value       = { for user in local.connect_users : user => jsonencode({ Version = "2012-10-17", Statement = [{ Sid = "LogInToProxy", Effect = "Allow", Action = ["rds-db:connect"], Resource = ["${local.user_arn_prefix}${local.resource_id}/${user}"] }] }) }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
