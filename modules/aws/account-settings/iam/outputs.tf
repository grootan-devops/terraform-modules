output "outbound_federation_issuer_url" {
  description = "Issuer URL that the service outside AWS must trust. Null when outbound_federation_enabled is false."
  type        = string
  value       = one(aws_iam_outbound_web_identity_federation.this[*].issuer_identifier)
}
