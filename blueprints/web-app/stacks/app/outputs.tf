output "url" {
  description = "Address of the app."
  type        = string
  value       = "https://${var.domain_name}"
}

output "role_arn" {
  description = "Role of the app, for more rights."
  type        = string
  value       = module.app.role_arns["web"]
}

output "cluster_name" {
  description = "Name of the ECS cluster."
  type        = string
  value       = module.app.name
}
