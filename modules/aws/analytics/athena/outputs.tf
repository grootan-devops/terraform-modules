output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts query results and customer content, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "workgroup_name" {
  description = "Workgroup name. Clients select it in their queries."
  value       = aws_athena_workgroup.this.name
}

output "workgroup_arn" {
  description = "Workgroup ARN. Use it in IAM policies that allow athena:StartQueryExecution on this workgroup."
  value       = aws_athena_workgroup.this.arn
}

output "data_catalog_names" {
  description = "Data catalog names keyed by the data_catalogs key."
  value       = { for key, catalog in aws_athena_data_catalog.this : key => catalog.name }
}

output "data_catalog_arns" {
  description = "Data catalog ARNs keyed by the data_catalogs key."
  value       = { for key, catalog in aws_athena_data_catalog.this : key => catalog.arn }
}
