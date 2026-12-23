output "arn" {
  description = "ARN of the table bucket. It is known to be ready when the bucket policy exists. Pass it to existing_table_bucket of another call and to replication.destinations of the source."
  type        = string
  value       = local.bucket_arn
  depends_on  = [aws_s3tables_table_bucket_policy.this]
}

output "name" {
  description = "Name of the table bucket. Athena shows it as the catalog s3tablescatalog/<name>."
  type        = string
  value       = local.bucket_name
  depends_on  = [aws_s3tables_table_bucket_policy.this]
}

output "namespaces" {
  description = "Name of each namespace of this call, by the key of namespaces. Pass one to tables[*].namespace of another call, so that it waits for the namespace."
  type        = map(string)
  value       = { for key, namespace in aws_s3tables_namespace.this : key => namespace.namespace }
}

output "table_arns" {
  description = "ARN of each table of this call, by the key of tables. For IAM policies and PutRows producers."
  type        = map(string)
  value       = { for key, table in aws_s3tables_table.this : key => table.arn }
  depends_on  = [aws_s3tables_table_policy.this]
}

output "reader_policy_json" {
  description = "IAM policy for a role that lists and reads the tables of the bucket, with your KMS keys. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role that reads and writes the tables of the bucket and creates namespaces and tables. It cannot delete or rename them. It includes what reader_policy_json allows."
  type        = string
  value       = local.access_policy_json.writer
}

output "replication_role_arn" {
  description = "ARN of the role that replicates the tables: the role of the module, or replication.role. Null without replication. The key policies and, in another account, the target bucket must allow it."
  type        = string
  value       = local.replication_role_arn
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}

output "alert_rule_arns" {
  description = "Label of each alert to the ARN of its EventBridge rule. Use it in the policy of the SNS topic."
  type        = map(string)
  value       = { for key, rule in aws_cloudwatch_event_rule.alert : key => rule.arn }
}
