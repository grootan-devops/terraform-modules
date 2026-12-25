output "id" {
  description = "Name of the workgroup (also of the namespace) or of the cluster, for redshift.workgroup.name or redshift.cluster.name of analytics/pipeline."
  type        = string
  value       = local.warehouse.id
}

output "arn" {
  description = "ARN of the workgroup or of the cluster, for redshift.workgroup.arn or redshift.cluster.arn of analytics/pipeline and for policies."
  type        = string
  value       = local.warehouse.arn
}

output "namespace_arn" {
  description = "ARN of the namespace, for integrations[*].target_arn of database/rds. Ready when allowed_sources are."
  type        = string
  value       = local.warehouse.namespace_arn
  depends_on  = [aws_redshift_resource_policy.this]
}

output "endpoint" {
  description = "Host name without port, for the settings of an app."
  type        = string
  value       = local.warehouse.endpoint
}

output "port" {
  description = "Port, for the rule in network/security-group."
  type        = number
  value       = var.port
}

output "database_name" {
  description = "Name of the first database."
  type        = string
  value       = local.warehouse.database_name
}

output "jdbc_url" {
  description = "Address for JDBC, without user and password, for destination.redshift.jdbc_url of analytics/firehose."
  type        = string
  value       = "jdbc:redshift://${local.warehouse.endpoint}:${var.port}/${local.warehouse.database_name}"
}

output "client_policy_json" {
  description = "IAM policy for a role that logs in without a password and runs SQL with the Data API. What it sees is decided by GRANT in the database. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.client_policy_json
}

output "data_role_arn" {
  description = "ARN of the role of data_access, for key policies, bucket policies and grants of analytics/lake-formation. Null without data_access."
  type        = string
  value       = local.own_role_arn
}

output "endpoint_addresses" {
  description = "Label of each entry of endpoints to its host name."
  type        = map(string)
  value       = merge({ for label, endpoint in aws_redshiftserverless_endpoint_access.this : label => endpoint.address }, { for label, endpoint in aws_redshift_endpoint_access.this : label => endpoint.address })
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
