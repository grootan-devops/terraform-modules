output "agent_arn" {
  description = "ARN of the agent, for the code that calls it."
  type        = string
  value       = module.agent.arn
}

output "invoke_policy_json" {
  description = "Lets an app call the agent. For inline_policies of its compute module."
  type        = string
  value       = module.agent.invoke_policy_json
}
