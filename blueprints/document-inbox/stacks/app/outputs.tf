output "function_names" {
  description = "Names of the functions, for your pipeline."
  type        = map(string)
  value       = { opener = module.opener.id, splitter = module.splitter.id, reader = module.reader.id }
}

output "deployer_role_arns" {
  description = "Roles that your pipeline takes to release code, by function. Each is null without pipeline_role_arns."
  type        = map(string)
  value       = { opener = module.opener.deployer_role_arn, splitter = module.splitter.deployer_role_arn, reader = module.reader.deployer_role_arn }
}

output "checker_image" {
  description = "Name of the image of the checker."
  type        = string
  value       = module.checker.id
}
