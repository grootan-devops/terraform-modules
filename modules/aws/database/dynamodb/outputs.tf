output "id" {
  description = "Name of the table again: AWS uses it as the ID."
  type        = string
  value       = aws_dynamodb_table.this.id
}

output "arn" {
  description = "ARN of the table, for IAM policies, database/dax, integration/appsync and backups."
  type        = string
  value       = aws_dynamodb_table.this.arn
}

output "name" {
  description = "Name of the table, for the settings of your app. An app in another account uses arn in its place."
  type        = string
  value       = aws_dynamodb_table.this.name
}

output "index_arns" {
  description = "Index name to its ARN in the first Region, for a policy that allows one index only."
  type        = map(string)
  value       = { for name in keys(local.projections) : name => "${aws_dynamodb_table.this.arn}/index/${name}" }
}

output "stream_arn" {
  description = "ARN of the stream, for event_sources of compute/lambda or a pipe. null without a stream. A stream that is turned off and on again has a new ARN."
  type        = string
  value       = local.stream_view_type == null ? null : aws_dynamodb_table.this.stream_arn
}

output "replica_arns" {
  description = "Region to the ARN of the copy there, for apps and policies in that Region."
  type        = map(string)
  value       = { for region in keys(var.replicas) : region => local.table_arns[region] }
}

output "replica_stream_arns" {
  description = "Region to the ARN of the stream of the copy there. Empty without a stream."
  type        = map(string)
  value       = local.stream_view_type == null ? {} : { for replica in aws_dynamodb_table.this.replica : replica.region_name => replica.stream_arn }
}

output "reader_policy_json" {
  description = "IAM policy that reads this table, its indexes and copies, with kms:Decrypt on your keys. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["reader"]
}

output "writer_policy_json" {
  description = "IAM policy that writes, changes and deletes items, with kms:Decrypt on your keys. An app that also reads needs both policies. For inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json["writer"]
}

output "stream_reader_policy_json" {
  description = "IAM policy that reads the stream, for the role of a Lambda function or pipe. null without a stream."
  type        = string

  value = local.stream_view_type == null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "ReadStream"
        Effect   = "Allow"
        Action   = local.stream_actions
        Resource = aws_dynamodb_table.this.stream_arn
        }, {
        Sid      = "FindStream"
        Effect   = "Allow"
        Action   = ["dynamodb:ListStreams"]
        Resource = "*"
      }],
      local.key_statements,
    )
  })
}

output "alarm_arns" {
  description = "Alarm key to ARN, for a composite alarm. Empty without alarms."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
