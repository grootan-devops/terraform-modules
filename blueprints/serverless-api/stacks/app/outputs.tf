output "url" {
  description = "Address of the API."
  type        = string
  value       = "https://${var.domain_name}"
}

output "function_name" {
  description = "Name of the function, for your pipeline."
  type        = string
  value       = module.function.id
}

output "deployer_role_arn" {
  description = "Role that your pipeline takes to release code. null without pipeline_role_arns."
  type        = string
  value       = module.function.deployer_role_arn
}
