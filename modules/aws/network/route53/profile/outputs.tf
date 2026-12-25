output "id" {
  description = "ID of the profile, rp-..., for existing_profile.id of another call or account. Ready when all settings are in it."
  type        = string
  value       = local.profile_id
  depends_on  = [aws_route53profiles_resource_association.this, aws_route53profiles_resource_association.firewall]
}

output "arn" {
  description = "ARN of the profile. Share it with resource_arns of security/ram. Null with existing_profile."
  type        = string
  value       = one(aws_route53profiles_profile.this[*].arn)
  depends_on  = [aws_route53profiles_resource_association.this, aws_route53profiles_resource_association.firewall]
}
