output "detector_id" {
  description = "GuardDuty detector ID for the Region. Pass it to organization or member configuration modules."
  value       = aws_guardduty_detector.this.id
}

output "account_id" {
  description = "Account ID the detector belongs to."
  value       = aws_guardduty_detector.this.account_id
}

output "features" {
  description = "Map of feature name to status for the features the module manages."
  value       = { for name, feature in aws_guardduty_detector_feature.this : name => feature.status }
}

output "publishing_destination_id" {
  description = "ID of the findings export destination."
  value       = aws_guardduty_publishing_destination.this.id
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the findings export, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "bucket_policy_statements" {
  description = "Bucket policy statements (GuardDutyBucketLocation and GuardDutyPutFindings) in the storage/s3/standard policy_statements shape, scoped to this detector. Pass them to storage/s3/standard before the destination is created."
  value       = local.bucket_policy_statements
}
