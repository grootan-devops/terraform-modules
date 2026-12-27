output "hosted_zone" {
  description = "Zone for project.hcl of the apps. null without domain_name."
  type        = object({ id = string, name = string })
  value       = one([for zone in module.zone : { id = zone.id, name = var.domain_name }])
}

output "name_servers" {
  description = "Give these to whoever owns the parent domain, or nothing finds your names."
  type        = list(string)
  value       = flatten(module.zone[*].name_servers)
}

output "image_urls" {
  description = "Address of each repository, by name with - in place of /."
  type        = map(string)
  value       = merge(module.images[*].repository_urls...)
}

output "pipeline_role_arns" {
  description = "Role of each pipeline, by label."
  type        = map(string)
  value       = { for label, role in module.pipeline_role : label => role.arn }
}

output "outside_program_users" {
  description = "User of each program outside AWS, by group and program. A person makes its key, never Terraform."
  type        = map(string)
  value       = { for label, user in module.outside_program : label => user.id }
}

output "license_arns" {
  description = "Counter of each license, by label."
  type        = map(string)
  value       = merge(module.licenses[*].license_arns...)
}
