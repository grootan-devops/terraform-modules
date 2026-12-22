output "id" {
  description = "ARN of the identity provider created first: the OIDC provider when oidc.create, else the SAML provider."
  value       = try(concat([for p in aws_iam_openid_connect_provider.this : p.arn], [for p in aws_iam_saml_provider.this : p.arn])[0], null)
}

output "arn" {
  description = "ARN of the identity provider created first: the OIDC provider when oidc.create, else the SAML provider. Same value as id."
  value       = try(concat([for p in aws_iam_openid_connect_provider.this : p.arn], [for p in aws_iam_saml_provider.this : p.arn])[0], null)
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>. The SAML provider is created with this name; the OIDC provider carries it in its Name tag."
  value       = local.rendered_name
}

output "oidc_provider_arn" {
  description = "ARN of the OIDC provider, or null when oidc.create is false."
  value       = one([for p in aws_iam_openid_connect_provider.this : p.arn])
}

output "oidc_provider_url" {
  description = "Issuer URL of the OIDC provider, or null when oidc.create is false. Use it as the Federated principal's key in role trust policies."
  value       = one([for p in aws_iam_openid_connect_provider.this : p.url])
}

output "saml_provider_arn" {
  description = "ARN of the SAML provider, or null when saml.create is false."
  value       = one([for p in aws_iam_saml_provider.this : p.arn])
}
