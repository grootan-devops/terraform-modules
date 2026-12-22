output "id" {
  description = "Bucket ID. The provider sets it to the bucket name."
  value       = aws_s3_bucket.this.id
}

output "arn" {
  description = "Bucket ARN. Pass it to integration/sqs producers, integration/sns publishers and to the destination's replication statements."
  value       = aws_s3_bucket.this.arn
}

output "name" {
  description = "Bucket name: <application>-<environment>-<name>-<8-character hash>, or bucket.name_override."
  value       = aws_s3_bucket.this.bucket
}

output "bucket_regional_domain_name" {
  description = "Regional domain name of the bucket (<bucket>.s3.<region>.amazonaws.com), the endpoint for clients and CloudFront origins."
  value       = aws_s3_bucket.this.bucket_regional_domain_name
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the bucket's objects, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "role_arn" {
  description = "ARN of the replication role. Null when replication.create is false."
  value       = one([for role in module.replication_role : role.arn])
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
