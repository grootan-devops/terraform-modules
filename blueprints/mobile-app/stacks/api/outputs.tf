output "api_url" {
  description = "Address of the GraphQL API, for the phone app and the website."
  type        = string
  value       = "https://${local.api_domain}/graphql"
}

output "function_name" {
  description = "Name of the function that answers the API, for your pipeline."
  type        = string
  value       = module.function.id
}

output "function_role_arn" {
  description = "Role of this function, for AWS IAM GRANT in the database."
  type        = string
  value       = module.function.role_arn
}

output "migrate_function_name" {
  description = "Name of the function that changes the tables, for your pipeline."
  type        = string
  value       = module.migrate.id
}

output "deployer_role_arns" {
  description = "Roles that your pipeline takes to release the code of each function and to start it. null without pipeline_role_arns."
  type        = object({ api = string, migrate = string })
  value       = { api = module.function.deployer_role_arn, migrate = module.migrate.deployer_role_arn }
}
