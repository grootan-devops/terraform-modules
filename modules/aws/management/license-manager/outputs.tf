output "name" {
  description = "Rendered base name application-environment-name, used in the Name tag."
  value       = local.rendered_name
}

output "license_configuration_arns" {
  description = "Map of license configuration name to license configuration ARN."
  value       = { for key, configuration in aws_licensemanager_license_configuration.this : key => configuration.arn }
}

output "license_configuration_owner_account_ids" {
  description = "Map of license configuration name to the owner account ID read back from License Manager."
  value       = { for key, configuration in aws_licensemanager_license_configuration.this : key => configuration.owner_account_id }
}

output "association_resource_arns" {
  description = "Map of association key to the associated resource ARN."
  value       = { for key, association in aws_licensemanager_association.this : key => association.resource_arn }
}
