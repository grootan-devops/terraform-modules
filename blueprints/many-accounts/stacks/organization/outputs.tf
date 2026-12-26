output "organization" {
  description = "ID and ARN of the organization, for everything that all accounts may use."
  type        = object({ id = string, arn = string })
  value       = { id = module.organization.id, arn = module.organization.arn }
}

output "account_ids" {
  description = "Name of each account to its ID. Write them into project.hcl and envs/*/env.hcl."
  type        = map(string)
  value       = module.organization.account_ids
}
