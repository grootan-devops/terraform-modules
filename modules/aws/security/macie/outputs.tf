output "account_status" {
  description = "Macie account status. ENABLED when classification and export are active."
  value       = aws_macie2_account.this.status
}

output "export_bucket_name" {
  description = "Bucket name the classification findings export writes to."
  value       = aws_macie2_classification_export_configuration.this.s3_destination[0].bucket_name
}

output "job_ids" {
  description = "Map of classification job key to job ID. Empty when classification_jobs is empty."
  value       = { for key, job in aws_macie2_classification_job.this : key => job.id }
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the export, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "bucket_policy_statements" {
  description = "Bucket policy statements (MacieBucketLocation and MaciePutFindings) in the storage/s3/standard policy_statements shape. Pass them to storage/s3/standard so the bucket accepts the findings export."
  value       = local.bucket_policy_statements
}
