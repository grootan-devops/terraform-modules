output "oidc_provider_arns" {
  description = "ARN of each oidc_providers entry, by key. Pass one to trusted_oidc of security/iam/role."
  type        = map(string)
  value       = { for key, provider in aws_iam_openid_connect_provider.this : key => provider.arn }
}

output "saml_provider_arns" {
  description = "ARN of each saml_providers entry, by key. Pass one to trusted_saml of security/iam/role."
  type        = map(string)
  value       = { for key, provider in aws_iam_saml_provider.this : key => provider.arn }
}
