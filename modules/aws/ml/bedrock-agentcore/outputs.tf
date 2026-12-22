output "id" {
  description = "Harness ID."
  value       = aws_bedrockagentcore_harness.this.harness_id
}

output "arn" {
  description = "Harness ARN. Callers pass it to InvokeHarness."
  value       = aws_bedrockagentcore_harness.this.arn
}

output "name" {
  description = "Harness name: the rendered name, hash-truncated to 40 characters, with underscores."
  value       = local.harness_name
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "role_arn" {
  description = "ARN of the agent's execution role."
  value       = aws_iam_role.harness.arn
}

output "role_name" {
  description = "Name of the agent's execution role, for attaching further policies."
  value       = aws_iam_role.harness.name
}

output "runtime_arn" {
  description = "ARN of the AgentCore runtime that AWS creates for the harness."
  value       = local.runtime_arn
}

output "memory_arn" {
  description = "ARN of the managed or existing memory. Null when memory.mode is disabled."
  value       = local.memory_arn
}

output "allowed_tools" {
  description = "Tools the agent may use, including the @gateway entry the module adds."
  value       = local.allowed_tools
}

output "gateway_id" {
  description = "Gateway ID. Null when gateway.create is false."
  value       = try(local.gateway.gateway_id, null)
}

output "gateway_arn" {
  description = "Gateway ARN. Null when gateway.create is false."
  value       = try(local.gateway.gateway_arn, null)
}

output "endpoint" {
  description = "MCP URL of the gateway, for other IAM-authenticated clients. Null when gateway.create is false. The harness itself has no URL: call InvokeHarness with arn."
  value       = try(local.gateway.gateway_url, null)
}

output "gateway_role_arn" {
  description = "ARN of the gateway's service role. Null when gateway.create is false."
  value       = try(aws_iam_role.gateway["this"].arn, null)
}

output "invoke_policy_json" {
  description = "IAM policy document that lets a caller invoke the agent. Attach it to the calling roles. Null with jwt_authorizer, where callers send a token instead."
  value = var.jwt_authorizer != null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "InvokeAgent"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:InvokeHarness", "bedrock-agentcore:InvokeAgentRuntime"]
        Resource = compact([aws_bedrockagentcore_harness.this.arn, local.runtime_arn])
      },
    ]
  })
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarm.alarm_arns
}
