output "id" {
  description = "Canary name (the provider ID)."
  value       = aws_synthetics_canary.this.id
}

output "arn" {
  description = "Canary ARN."
  value       = aws_synthetics_canary.this.arn
}

output "name" {
  description = "Canary name as created (rendered name lowercased, truncated when longer than 21 characters)."
  value       = aws_synthetics_canary.this.name
}

output "role_arn" {
  description = "Execution role ARN built by security/iam/role."
  value       = module.execution_role.arn
}

output "kms_key_arn" {
  description = "The caller's KMS key ARN that encrypts the canary artifacts."
  value       = data.aws_kms_key.this.arn
}
