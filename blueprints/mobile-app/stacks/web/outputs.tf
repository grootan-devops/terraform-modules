output "url" {
  description = "Address of the website."
  type        = string
  value       = "https://${var.domain_name}"
}

output "admin_url" {
  description = "Address of the admin page."
  type        = string
  value       = local.admin_url
}

output "website_id" {
  description = "ID of the website, for the commands of your pipeline."
  type        = string
  value       = module.website.id
}

output "pipeline_role_arn" {
  description = "Role that your pipeline takes to release the website and upload the admin page. null without pipeline_role_arns."
  type        = string
  value       = one(module.pipeline_role[*].arn)
}
