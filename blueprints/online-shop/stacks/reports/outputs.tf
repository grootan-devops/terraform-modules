output "pipeline_arn" {
  description = "Workflow that makes the reports each night. Start it by hand to load older days again."
  type        = string
  value       = module.nightly.arn
}

output "analysts_role_arn" {
  description = "Role for people who ask questions about sales. Null without analyst_role_arns."
  type        = string
  value       = one(module.analysts[*].arn)
}

output "analyst_workgroup" {
  description = "Workgroup in Athena for these people."
  type        = string
  value       = module.analyst_queries.name
}

output "finance_address" {
  description = "Address of the data warehouse for reporting tools, over the VPN. Null without it."
  type        = string
  value       = one(module.finance[*].jdbc_url)
}

output "best_sellers_deployer_role_arn" {
  description = "Role that your pipeline takes to release the code of the best sellers. Null without pipeline_role_arns."
  type        = string
  value       = module.best_sellers.deployer_role_arn
}
