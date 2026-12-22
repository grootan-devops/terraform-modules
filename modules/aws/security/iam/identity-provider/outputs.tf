output "id" {
  description = "Provider ID, which is its ARN."
  type        = string
  value       = one(concat(aws_iam_openid_connect_provider.this[*].id, aws_iam_saml_provider.this[*].id))
}

output "arn" {
  description = "Provider ARN. Pass it to trusted_oidc or trusted_saml of security/iam/role."
  type        = string
  value       = one(concat(aws_iam_openid_connect_provider.this[*].arn, aws_iam_saml_provider.this[*].arn))
}
