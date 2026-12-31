output "id" {
  description = "Name of the function."
  type        = string
  value       = local.function.function_name
}

output "arn" {
  description = "ARN of the function without a version, for policies. To call it, use alias_arn."
  type        = string
  value       = local.function.arn
}

output "alias_arn" {
  description = "ARN that callers use, for integration/eventbridge/rules, integration/sns, storage/s3 and all other modules that call a function. It is the ARN of the alias, or of the function with capacity_provider."
  type        = string
  value       = local.target
  depends_on  = [aws_lambda_provisioned_concurrency_config.this, aws_lambda_provisioned_concurrency_config.scaled, aws_lambda_function_scaling_config.this]
}

output "invoke_arn" {
  description = "Address of the alias for API Gateway, for integration/api-gateway/rest and http."
  type        = string
  value       = local.managed ? local.function.invoke_arn : local.alias.invoke_arn
}

output "function_url" {
  description = "HTTPS address of the function, for network/cloudfront. Null without function_url."
  type        = string
  value       = one(aws_lambda_function_url.this[*].function_url)
}

output "role_arn" {
  description = "ARN of the role of the function, for policies of buckets, queues, keys and secrets."
  type        = string
  value       = module.role.arn
}

output "deployer_role_arn" {
  description = "ARN of the role for your pipeline. Null without deployer."
  type        = string
  value       = one(module.deployer_role[*].arn)
}

output "release_name" {
  description = "Name of the CodeDeploy application and of its deployment group, for the release command of your pipeline. Null without release."
  type        = string
  value       = one(aws_codedeploy_deployment_group.this[*].deployment_group_name)
}

output "capacity_provider_arn" {
  description = "ARN of the capacity provider that the module made, for capacity_provider.arn of other functions. Null without one."
  type        = string
  value       = one(aws_lambda_capacity_provider.this[*].arn)
}

output "layer_arns" {
  description = "Label to ARN of the layers that the module made, for layer_arns of other functions."
  type        = map(string)
  value       = { for label, layer in aws_lambda_layer_version.this : label => layer.arn }
}

output "alarm_arns" {
  description = "Alarm key to ARN, for a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
