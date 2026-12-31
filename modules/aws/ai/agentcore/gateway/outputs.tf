output "id" {
  description = "ID of the gateway."
  type        = string
  value       = aws_bedrockagentcore_gateway.this.gateway_id
}

output "arn" {
  description = "ARN of the gateway. For the gateways input of ai/agentcore/agent."
  type        = string
  value       = aws_bedrockagentcore_gateway.this.gateway_arn
}

output "url" {
  description = "Address of the gateway. With protocol mcp it is the address for MCP clients. With http add /<target>/invocations."
  type        = string
  value       = aws_bedrockagentcore_gateway.this.gateway_url
}

output "role_arn" {
  description = "ARN of the role of the gateway. For the policy of a function, secret, bucket or key in another account."
  type        = string
  value       = local.role_arn
}

output "invoke_policy_json" {
  description = "Policy for the role of a caller with authorizer iam: it may call this gateway. For inline_policies of security/iam/role. Null with authorizer jwt."
  type        = string
  value       = local.invoke_policy_json
}

output "target_ids" {
  description = "Target label to its ID. For the command that reads the tool list of an MCP server again."
  type        = map(string)
  value       = { for label, target in aws_bedrockagentcore_gateway_target.this : label => target.target_id }
}

output "api_key_provider_arns" {
  description = "Label of api_keys to the ARN of the saved login."
  type        = map(string)
  value       = { for label, provider in aws_bedrockagentcore_api_key_credential_provider.this : label => provider.credential_provider_arn }
}

output "oauth_provider_arns" {
  description = "Label of oauth_clients to the ARN of the saved login."
  type        = map(string)
  value       = { for label, provider in aws_bedrockagentcore_oauth2_credential_provider.this : label => provider.credential_provider_arn }
}

output "policy_engine_arn" {
  description = "ARN of the policy engine. Null without policies."
  type        = string
  value       = one(values(aws_bedrockagentcore_policy_engine.this)[*].policy_engine_arn)
}

output "alarm_arns" {
  description = "Alarm key to its ARN. For a composite alarm."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
