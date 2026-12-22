output "id" {
  description = "Table ID. The resource has no separate ID, so this is the table ARN."
  value       = aws_s3tables_table.this.arn
}

output "arn" {
  description = "Table ARN (arn:<partition>:s3tables:<region>:<account>:bucket/<bucket>/table/<table id>). Pass it to storage/s3tables-replication table_replications."
  value       = aws_s3tables_table.this.arn
}

output "name" {
  description = "Table name, as given."
  value       = aws_s3tables_table.this.name
}

output "namespace" {
  description = "Namespace that holds the table, as given."
  value       = aws_s3tables_table.this.namespace
}

output "table_bucket_arn" {
  description = "ARN of the table bucket that holds the table."
  value       = aws_s3tables_table.this.table_bucket_arn
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key the module checked for this table: encryption.kms_key_arn when set, otherwise the inherited bucket key (kms_key_arn). Never null."
  value       = data.aws_kms_key.this.arn
}

output "warehouse_location" {
  description = "S3 URI of the table's warehouse location, the location Iceberg clients read and write."
  value       = aws_s3tables_table.this.warehouse_location
}

output "reader_policy_json" {
  description = "IAM policy JSON for a reader role: s3tables:GetTableData and s3tables:GetTableMetadataLocation on this table, and kms:Decrypt and kms:GenerateDataKey on the table key. Attach it to each reader role; the module attaches nothing."
  value       = local.reader_policy
}

output "writer_policy_json" {
  description = "IAM policy JSON for a writer role: the reader actions plus s3tables:PutTableData and s3tables:UpdateTableMetadataLocation on this table, and kms:Decrypt and kms:GenerateDataKey on the table key. Attach it to each writer role; the module attaches nothing."
  value       = local.writer_policy
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
