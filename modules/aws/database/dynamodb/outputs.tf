output "id" {
  description = "Table name (the provider id)."
  value       = aws_dynamodb_table.this.id
}

output "arn" {
  description = "Table ARN."
  value       = aws_dynamodb_table.this.arn
}

output "name" {
  description = "Rendered table name <application>-<environment>-<name>."
  value       = aws_dynamodb_table.this.name
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "stream_arn" {
  description = "Latest DynamoDB Streams ARN, for compute/lambda event_sources. Null when stream.enabled = false. Changes whenever the stream is turned off and on."
  value       = var.stream.enabled ? aws_dynamodb_table.this.stream_arn : null
}

output "index_arns" {
  description = "Map of secondary index name (global and local) to its ARN <table arn>/index/<name>. Empty map without indexes."
  value       = local.index_arns
}

output "replica_arns" {
  description = "Map of replica Region to replica table ARN arn:<partition>:dynamodb:<region>:<account>:table/<name>, known at plan. Empty map without replicas."
  value       = local.replica_arns
}

output "replica_stream_arns" {
  description = "Map of replica Region to that replica's latest DynamoDB Streams ARN (each replica has its own stream), known after apply. Empty map without replicas."
  value       = { for replica in aws_dynamodb_table.this.replica : replica.region_name => replica.stream_arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}
