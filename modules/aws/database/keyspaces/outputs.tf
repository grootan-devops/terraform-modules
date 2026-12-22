output "id" {
  description = "Keyspace name (the provider id)."
  value       = aws_keyspaces_keyspace.this.id
}

output "name" {
  description = "Keyspace name <application>_<environment>_<name>."
  value       = aws_keyspaces_keyspace.this.name
}

output "arn" {
  description = "Keyspace ARN."
  value       = aws_keyspaces_keyspace.this.arn
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "table_arns" {
  description = "Map of table key (the table name) to table ARN. Empty map when tables = {}."
  value       = { for key, table in aws_keyspaces_table.this : key => table.arn }
}

output "reader_policy_json" {
  description = "IAM identity policy JSON for readers: cassandra:Select on every table and the system keyspaces, kms:Decrypt and kms:DescribeKey through Keyspaces. Attach it to roles you build (for example with security/iam/role). Null when tables = {}."
  value       = length(var.tables) > 0 ? data.aws_iam_policy_document.reader["this"].json : null
}

output "writer_policy_json" {
  description = "IAM identity policy JSON for writers: the reader statements plus cassandra:Modify on every table and the KMS encrypt and data-key actions through Keyspaces. Null when tables = {}."
  value       = length(var.tables) > 0 ? data.aws_iam_policy_document.writer["this"].json : null
}

output "alarm_arns" {
  description = "Map of <table_key>/<alarm_key> to alarm ARN. Empty when alarms are off."
  value       = merge({}, [for table_key, alarms in module.alarms : { for key, arn in alarms.alarm_arns : "${table_key}/${key}" => arn }]...)
}
