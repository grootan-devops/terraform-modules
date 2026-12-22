output "id" {
  description = "Secret ID (the secret ARN)."
  value       = aws_secretsmanager_secret.this.id
}

output "arn" {
  description = "Secret ARN, including the random six-character suffix AWS adds. Use it, not the name, in IAM policies."
  value       = aws_secretsmanager_secret.this.arn
}

output "name" {
  description = "Secret name <application>-<environment>-<name>."
  value       = aws_secretsmanager_secret.this.name
}

output "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the secret, read back from KMS."
  value       = data.aws_kms_key.this.arn
}

output "version_id" {
  description = "Version ID written from secret_string_wo; null when secret_string_wo_version is null. Holds no part of the value."
  value       = one([for version in aws_secretsmanager_secret_version.this : version.version_id])
}
