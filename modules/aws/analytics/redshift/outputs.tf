output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the namespace and its managed admin secret, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "namespace_name" {
  description = "Namespace name. Use it in cluster-level IAM policies and in Redshift Data API calls."
  value       = aws_redshiftserverless_namespace.this.namespace_name
}

output "namespace_arn" {
  description = "Namespace ARN."
  value       = aws_redshiftserverless_namespace.this.arn
}

output "admin_password_secret_arn" {
  description = "ARN of the Secrets Manager secret that Redshift manages for the admin user. Read it in the consumer's own stack; this module never reads the secret value."
  value       = aws_redshiftserverless_namespace.this.admin_password_secret_arn
  sensitive   = false
}

output "workgroup_name" {
  description = "Workgroup name."
  value       = aws_redshiftserverless_workgroup.this.workgroup_name
}

output "workgroup_arn" {
  description = "Workgroup ARN."
  value       = aws_redshiftserverless_workgroup.this.arn
}

output "endpoint_address" {
  description = "Workgroup endpoint address. Empty until the workgroup is available."
  value       = try(aws_redshiftserverless_workgroup.this.endpoint[0].address, null)
}

output "endpoint_port" {
  description = "Workgroup endpoint port."
  value       = try(aws_redshiftserverless_workgroup.this.endpoint[0].port, null)
}
