output "id" {
  description = "Domain ID (domain_id, <account>/<domain name>)."
  value       = aws_opensearch_domain.this.domain_id
}

output "arn" {
  description = "Domain ARN."
  value       = aws_opensearch_domain.this.arn
}

output "name" {
  description = "Domain name: <application>-<environment>-<name>, truncated to 23 characters plus - and a 4-character MD5 when longer than 28."
  value       = aws_opensearch_domain.this.domain_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the domain and log groups, read back from the key."
  value       = data.aws_kms_key.this.arn
}

output "endpoint" {
  description = "Domain endpoint for signed HTTPS requests (the VPC endpoint for a VPC domain)."
  value       = aws_opensearch_domain.this.endpoint
}

output "endpoint_v2" {
  description = "Dual-stack domain endpoint. Null unless endpoint.ip_address_type = dualstack."
  value       = var.endpoint.ip_address_type == "dualstack" ? aws_opensearch_domain.this.endpoint_v2 : null
}

output "dashboard_endpoint" {
  description = "OpenSearch Dashboards endpoint (<endpoint>/_dashboards)."
  value       = aws_opensearch_domain.this.dashboard_endpoint
}

output "dashboard_endpoint_v2" {
  description = "Dual-stack OpenSearch Dashboards endpoint. Null unless endpoint.ip_address_type = dualstack."
  value       = var.endpoint.ip_address_type == "dualstack" ? aws_opensearch_domain.this.dashboard_endpoint_v2 : null
}

output "security_group_id" {
  description = "ID of the domain's security group. Null for a public domain."
  value       = one(aws_security_group.this[*].id)
}

output "role_arn" {
  description = "ARN of the Cognito access role. Null when cognito is null."
  value       = one(module.cognito_role[*].arn)
}

output "log_group_arns" {
  description = "Map of log type (for example AUDIT_LOGS) to log group ARN. Empty when logging.log_types is empty."
  value       = { for type, log_group in module.log_group : type => log_group.arn }
}

output "client_policy_json" {
  description = "Least-privilege IAM identity policy (es:ESHttp* on the domain's subresources) to attach to client roles."
  value       = local.client_policy_json
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
