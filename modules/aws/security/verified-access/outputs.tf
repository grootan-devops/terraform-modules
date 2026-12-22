output "instance_id" {
  description = "Verified Access instance ID."
  value       = aws_verifiedaccess_instance.this.id
}

output "trust_provider_ids" {
  description = "Trust provider IDs keyed by the trust_providers label."
  value       = { for key, t in aws_verifiedaccess_trust_provider.this : key => t.id }
}

output "group_ids" {
  description = "Group IDs keyed by the groups label."
  value       = { for key, g in aws_verifiedaccess_group.this : key => g.id }
}

output "endpoint_ids" {
  description = "Endpoint IDs keyed by the endpoints label."
  value       = { for key, e in aws_verifiedaccess_endpoint.this : key => e.id }
}

output "endpoint_domains" {
  description = "Generated endpoint domain names keyed by the endpoints label. Point DNS for application_domain at these. Unknown until apply."
  value       = { for key, e in aws_verifiedaccess_endpoint.this : key => e.endpoint_domain }
}

output "kms_key_arn" {
  description = "ARN of the KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}
