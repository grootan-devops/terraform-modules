output "arn" {
  description = "Trail ARN. Pass it to the event rules or dashboards that read the trail."
  value       = aws_cloudtrail.this.arn
}

output "name" {
  description = "Trail name, <application>-<environment>-<name>."
  value       = aws_cloudtrail.this.name
}

output "home_region" {
  description = "Region that stores the trail configuration. Multi-Region trails log from every Region to this home Region."
  value       = aws_cloudtrail.this.home_region
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the log files, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "bucket_policy_statements" {
  description = "Bucket policy statements (AWSCloudTrailAclCheck and AWSCloudTrailWrite) in the storage/s3/standard policy_statements shape. Pass them to storage/s3/standard so the bucket accepts log delivery."
  value       = local.bucket_policy_statements
}
