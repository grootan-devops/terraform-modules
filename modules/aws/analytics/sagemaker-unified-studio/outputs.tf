output "id" {
  description = "Domain ID (dzd_...)."
  value       = aws_datazone_domain.this.id
}

output "arn" {
  description = "Domain ARN."
  value       = aws_datazone_domain.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>."
  value       = local.rendered_name
}

output "portal_url" {
  description = "URL of the SageMaker Unified Studio portal for this domain. Users sign in through IAM Identity Center."
  value       = aws_datazone_domain.this.portal_url
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the domain, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}
