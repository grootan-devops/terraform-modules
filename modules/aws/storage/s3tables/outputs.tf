output "id" {
  description = "Table bucket ID. The resource has no separate ID, so this is the table bucket ARN."
  value       = aws_s3tables_table_bucket.this.arn
}

output "arn" {
  description = "Table bucket ARN. Pass it to storage/s3tables-table table_bucket_arn and to storage/s3tables-replication."
  value       = aws_s3tables_table_bucket.this.arn
}

output "name" {
  description = "Table bucket name, <application>-<environment>-<name>."
  value       = aws_s3tables_table_bucket.this.name
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that is the table bucket's default encryption key, read back from the key. Never null. Pass it to storage/s3tables-table kms_key_arn."
  value       = data.aws_kms_key.this.arn
}

output "namespaces" {
  description = "Map of namespace name to namespace name, read from the created namespaces. Reference an entry in storage/s3tables-table namespace so the table waits for its namespace."
  value       = { for key, namespace in aws_s3tables_namespace.this : key => namespace.namespace }
}

output "owner_account_id" {
  description = "Account ID that owns the table bucket."
  value       = aws_s3tables_table_bucket.this.owner_account_id
}

output "reader_policy_json" {
  description = "IAM policy JSON for a reader role: s3tables:GetTableData and s3tables:GetTableMetadataLocation on every table in the bucket, and kms:Decrypt and kms:GenerateDataKey on the bucket key. Attach it to each reader role; the module attaches nothing."
  value       = local.reader_policy
}

output "writer_policy_json" {
  description = "IAM policy JSON for a writer role: the reader actions plus s3tables:PutTableData and s3tables:UpdateTableMetadataLocation on every table in the bucket, and kms:Decrypt and kms:GenerateDataKey on the bucket key. Attach it to each writer role; the module attaches nothing."
  value       = local.writer_policy
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
