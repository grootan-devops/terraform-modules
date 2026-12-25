output "id" {
  description = "Name of the web function."
  type        = string
  value       = aws_lambdaweb_function.this.function_name
}

output "arn" {
  description = "ARN of the web function, for policies of a pipeline."
  type        = string
  value       = aws_lambdaweb_function.this.arn
}

output "endpoint_domain_names" {
  description = "Label of each endpoint to its host name, without https://, for domain_name of an origin in network/cloudfront or the settings of a client. Null for PerRegion, see regional_domain_names."
  type        = map(string)
  value       = { for label, endpoint in aws_lambdaweb_function_endpoint.this : label => endpoint.domain_name == "" ? null : endpoint.domain_name }
}

output "regional_domain_names" {
  description = "Label of each endpoint to a map of Region to host name, for network/route53/zone with type PerRegion."
  type        = map(map(string))
  value       = { for label, endpoint in aws_lambdaweb_function_endpoint.this : label => endpoint.regional_domain_names }
}

output "endpoint_arns" {
  description = "Label of each endpoint to its ARN, for the policy of a caller."
  type        = map(string)
  value       = { for label, endpoint in aws_lambdaweb_function_endpoint.this : label => endpoint.arn }
}

output "invoke_policy_json" {
  description = "IAM policy that calls the endpoints that are not public. For inline_policies of security/iam/role. Null when all are public."
  type        = string
  value = length(local.private_endpoints) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "CallWebFunction"
      Effect   = "Allow"
      Action   = "lambda:InvokeWebFunctionEndpoint"
      Resource = [for label in local.private_endpoints : "${local.function_arn}/endpoint/${label}"]
    }]
  })
}

output "execution_role_arn" {
  description = "ARN of the role of your code, for policies of buckets, keys and other resources that it uses."
  type        = string
  value       = local.execution_role_arn
}

output "connector_version_arn" {
  description = "ARN of the newest version of the network connector, for network.connector of another call. Null without network."
  type        = string
  value       = local.connector_arn
}

output "alarm_arns" {
  description = "Key of each alarm to its ARN, for a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
