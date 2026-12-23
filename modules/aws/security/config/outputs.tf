output "recorder_name" {
  description = "Configuration recorder name, <application>-<environment>-<name>."
  value       = aws_config_configuration_recorder.this.name
}

output "delivery_channel_name" {
  description = "Delivery channel name, equal to the recorder name."
  value       = aws_config_delivery_channel.this.name
}

output "role_arn" {
  description = "ARN of the recorder role the module creates. Grant nothing else to it."
  value       = aws_iam_role.recorder.arn
}

output "rule_arns" {
  description = "Map of rule key to Config rule ARN. Empty when rules is empty."
  value       = { for key, rule in aws_config_config_rule.this : key => rule.arn }
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the delivery, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "bucket_policy_statements" {
  description = "Bucket policy statements (ConfigBucketPermissionsCheck and ConfigBucketDelivery) in the storage/s3/standard policy_statements shape. Pass them to storage/s3/standard so the bucket accepts delivery."
  value       = local.bucket_policy_statements
}
