output "id" {
  description = "Proxy resource ID (prx-...), the last segment of the proxy ARN. Use it in the rds-db:connect resource arn:<partition>:rds-db:<region>:<account>:dbuser:<id>/<db_user>."
  value       = split(":", aws_db_proxy.this.arn)[6]
}

output "arn" {
  description = "Proxy ARN."
  value       = aws_db_proxy.this.arn
}

output "name" {
  description = "Proxy name, <application>-<environment>-<name>."
  value       = aws_db_proxy.this.name
}

output "role_arn" {
  description = "ARN of the IAM role the proxy uses to read its secrets."
  value       = module.role.arn
}

output "endpoint" {
  description = "Default read/write endpoint hostname. Port 5432; TLS is required (sslmode=require or stricter)."
  value       = aws_db_proxy.this.endpoint
}

output "endpoints" {
  description = "Map of endpoints key to the additional endpoint hostname. Empty when endpoints is empty."
  value       = { for key, endpoint in aws_db_proxy_endpoint.this : key => endpoint.endpoint }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = module.alarms.alarm_arns
}
