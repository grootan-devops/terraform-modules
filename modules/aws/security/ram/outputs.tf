output "name" {
  description = "Rendered base name <application>-<environment>-<name>; prefix of every share name."
  value       = local.rendered_name
}

output "share_arns" {
  description = "Map of share key to resource share ARN. Empty when no shares are set."
  value       = { for key, share in aws_ram_resource_share.this : key => share.arn }
}

output "share_ids" {
  description = "Map of share key to resource share ID (the provider sets the ID to the share ARN). Empty when no shares are set."
  value       = { for key, share in aws_ram_resource_share.this : key => share.id }
}

output "organization_sharing_enabled" {
  description = "Whether this instance manages RAM sharing with AWS Organizations (organization.enable_sharing)."
  value       = length(aws_ram_sharing_with_organization.this) > 0
}

output "invitation_resource_share_arns" {
  description = "Map of invitation key to the ARN of the accepted resource share. Empty when no invitations are set."
  value       = { for key, accepter in aws_ram_resource_share_accepter.this : key => accepter.share_arn }
}
