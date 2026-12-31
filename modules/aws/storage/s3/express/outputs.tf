output "id" {
  description = "Whole name of the bucket, <name>--<zone_id>--x-s3. Ready when its policy and encryption are."
  type        = string
  value       = aws_s3_directory_bucket.this.bucket
  depends_on  = [aws_s3_bucket_policy.this, aws_s3_bucket_server_side_encryption_configuration.this]
}

output "arn" {
  description = "ARN of the bucket, arn:aws:s3express:..., for policies of roles, and for the policy of the bucket that takes an inventory."
  type        = string
  value       = aws_s3_directory_bucket.this.arn
}

output "reader_policy_json" {
  description = "IAM policy for a role that reads and lists every file. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role that reads, writes and deletes every file. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json.writer
}

output "access_point_names" {
  description = "Label of each access point to its name, which apps use in place of the name of the bucket."
  type        = map(string)
  value       = { for label, point in aws_s3_access_point.this : label => point.name }
  depends_on  = [aws_s3control_directory_bucket_access_point_scope.this, aws_s3control_access_point_policy.this]
}

output "access_point_arns" {
  description = "Label of each access point to its ARN, for policies of roles."
  type        = map(string)
  value       = { for label, point in aws_s3_access_point.this : label => point.arn }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
