output "id" {
  description = "Name of the bucket. It is ready before the bucket policy; use ready.name where a service checks the policy."
  type        = string
  value       = aws_s3_bucket.this.id
}

output "arn" {
  description = "ARN of the bucket, for IAM policies, queues, topics and CloudFront. It is ready before the bucket policy, so that the policy can name what uses this ARN."
  type        = string
  value       = aws_s3_bucket.this.arn
}

output "name" {
  description = "Name of the bucket with its suffix, for the settings of an app. The same as id."
  type        = string
  value       = aws_s3_bucket.this.bucket
}

output "ready" {
  description = "Name and ARN of the bucket, only when its policy, versioning, encryption and Object Lock are set. Use it for services that send logs, and as the target of replication."
  type        = object({ name = string, arn = string })
  value       = { name = aws_s3_bucket.this.bucket, arn = aws_s3_bucket.this.arn }

  depends_on = [
    aws_s3_bucket_policy.this, aws_s3_bucket_versioning.this, aws_s3_bucket_server_side_encryption_configuration.this,
    aws_s3_bucket_object_lock_configuration.this,
  ]
}

output "bucket_regional_domain_name" {
  description = "DNS name of the bucket in its Region, for the origin of network/cloudfront."
  type        = string
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}

output "reader_policy_json" {
  description = "IAM policy for a role of this account that lists and reads every file. Attach it with inline_policies of security/iam/role or of a compute module."
  type        = string
  value       = local.role_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role of this account that lists, reads, writes and deletes every file. Old versions stay out of reach. Attach it like reader_policy_json."
  type        = string
  value       = local.role_policy_json.writer
}

output "file_versions" {
  description = "Path in files to the version ID of the file, for code.s3.version of compute/lambda and other settings that name one version. It waits until the file is there."
  type        = map(string)
  value       = { for path, file in aws_s3_object.this : path => file.version_id }
}

output "replication_role_arn" {
  description = "ARN of the role that copies files, for replication_sources of the target and for its key policy. It is built from the name, so it is known before the role exists, and also without replication."
  type        = string
  value       = var.replication_role.role == null ? "arn:${local.partition}:iam::${local.account_id}:role/${local.replication_role_name}" : var.replication_role.role.arn
}

output "access_point_arns" {
  description = "Label of access_points to ARN, for the IAM policies of the apps that use it. An app can use the ARN in place of a bucket name."
  type        = map(string)
  value       = { for key, point in aws_s3_access_point.this : key => point.arn }
}

output "alarm_arns" {
  description = "Alarm key to ARN, for a composite alarm. Empty while alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
