output "pipeline_arn" {
  description = "The workflow, to start it by hand with aws stepfunctions start-execution."
  type        = string
  value       = module.pipeline.arn
}

output "query_workgroup_name" {
  description = "Workgroup of Athena for people who ask questions."
  type        = string
  value       = module.pipeline.query_workgroup_name
}

output "query_user_policy_json" {
  description = "Lets a person or app ask questions about silver and gold, and nothing else."
  type        = string
  value       = module.pipeline.query_user_policy_json
}
