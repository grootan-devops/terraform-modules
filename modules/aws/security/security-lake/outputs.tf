output "data_lake_arn" {
  description = "ARN of the Security Lake data lake in this Region."
  value       = aws_securitylake_data_lake.this.arn
}

output "s3_bucket_arn" {
  description = "ARN of the S3 bucket Security Lake writes to. Encrypted with kms_key_arn."
  value       = aws_securitylake_data_lake.this.s3_bucket_arn
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the data lake, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "log_source_ids" {
  description = "Map of AWS log source name to the log source resource ID."
  value       = { for name, source in aws_securitylake_aws_log_source.this : name => source.id }
}

output "subscriber_arns" {
  description = "Map of subscriber name to subscriber ARN."
  value       = { for name, sub in aws_securitylake_subscriber.this : name => sub.arn }
}

output "subscriber_endpoints" {
  description = "Map of subscriber name to the endpoint the subscriber reads from (S3 access point or Lake Formation resource link)."
  value       = { for name, sub in aws_securitylake_subscriber.this : name => sub.subscriber_endpoint }
}

output "subscriber_role_arns" {
  description = "Map of subscriber name to the IAM role Security Lake created for the subscriber."
  value       = { for name, sub in aws_securitylake_subscriber.this : name => sub.role_arn }
}

output "subscriber_resource_share_arns" {
  description = "Map of subscriber name to the RAM resource share ARN that shares the data with the subscriber account."
  value       = { for name, sub in aws_securitylake_subscriber.this : name => sub.resource_share_arn }
}
