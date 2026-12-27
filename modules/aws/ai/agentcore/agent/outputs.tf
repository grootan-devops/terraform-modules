output "id" {
  description = "ID of the harness or the runtime."
  type        = string
  value       = local.agent_id
}

output "arn" {
  description = "ARN of the harness or the runtime. Callers use it in InvokeHarness or InvokeAgentRuntime."
  type        = string
  value       = local.agent_arn
}

output "name" {
  description = "Name of the agent, <application>_<environment>_<name> or agent_name."
  type        = string
  value       = local.agent_name
}

output "type" {
  description = "harness or runtime. It says how to call the agent."
  type        = string
  value       = var.type
}

output "runtime_arn" {
  description = "ARN of the runtime. For a harness it is the runtime that AWS makes behind it. For a runtime target of ai/agentcore/gateway."
  type        = string
  value       = local.runtime_arn
}

output "role_arn" {
  description = "ARN of the role of the agent. For the policy of a gateway, memory, key or bucket that the agent uses."
  type        = string
  value       = local.role_arn
}

output "invoke_policy_json" {
  description = "Policy for the role of a caller: it may call this agent. For inline_policies of security/iam/role. Null with jwt."
  type        = string
  value       = local.invoke_policy_json
}

output "caller_role_arn" {
  description = "Role that the roles in shared_with assume to call a harness. Null without shared_with and for a runtime, which they call directly."
  type        = string
  value       = one(module.caller_role[*].arn)
}

output "endpoint_arns" {
  description = "Name of an endpoint to its ARN, with DEFAULT. For the policy of a caller that may use only one of them, together with the output arn: AWS checks both."
  type        = map(string)
  value       = local.endpoint_arns
}

output "memory_id" {
  description = "ID of the memory that the module made. Null without it. For apps that read the memory."
  type        = string
  value       = one(aws_bedrockagentcore_memory.this[*].id)
}

output "memory_arn" {
  description = "ARN of the memory that the agent uses. Null without memory. For memory.existing of another agent."
  type        = string
  value       = local.memory_arn
}

output "memory_strategies" {
  description = "Label of a strategy to its strategy_id and namespace. An episodic one has <label>-lessons too. For memory.existing.strategies and memories of another agent. Empty without strategies."
  type        = map(object({ strategy_id = string, namespace = string }))
  value       = local.memory_strategies
}

output "gateway_arn" {
  description = "ARN of the own gateway. Null without it. For gateways of another agent."
  type        = string
  value       = local.gateway_arn
}

output "gateway_url" {
  description = "Address of the own gateway for other MCP clients. Null without it."
  type        = string
  value       = one(module.gateway[*].url)
}

output "browser_arn" {
  description = "ARN of the browser that the agent uses. Null without it. For browser.existing of another agent."
  type        = string
  value       = local.browser_arn
}

output "code_interpreter_arn" {
  description = "ARN of the code interpreter that the agent uses. Null without it. For code_interpreter.existing of another agent."
  type        = string
  value       = local.sandbox_arn
}

output "alarm_arns" {
  description = "Alarm key to its ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
