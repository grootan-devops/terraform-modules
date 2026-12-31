output "assistant" {
  description = "The assistant: its address for the shop, and the policy to call it."
  type        = object({ arn = string, invoke_policy_json = string })
  value       = { arn = module.assistant.arn, invoke_policy_json = module.assistant.invoke_policy_json }
}

output "manuals_bucket" {
  description = "Bucket for the manuals. The assistant reads new ones once a day."
  type        = string
  value       = module.manuals.name
}
