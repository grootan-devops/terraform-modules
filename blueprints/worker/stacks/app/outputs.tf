output "worker_name" {
  description = "Name of the function, for your pipeline."
  type        = string
  value       = module.worker.id
}

output "deployer_role_arn" {
  description = "Role that your pipeline takes to release code. null without pipeline_role_arns."
  type        = string
  value       = module.worker.deployer_role_arn
}
