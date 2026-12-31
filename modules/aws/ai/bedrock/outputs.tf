output "id" {
  description = "ID of the guardrail. Null with guardrail = null."
  type        = string
  value       = one(aws_bedrock_guardrail.this[*].guardrail_id)
}

output "arn" {
  description = "ARN of the guardrail, without a version. Null with guardrail = null. For guardrail.arn of ai/agentcore/agent and enforced_guardrail.arn of account-settings/bedrock."
  type        = string
  value       = local.guardrail_arn
}

output "guardrail_version" {
  description = "Number of the newest published version, or DRAFT with publish_version = false. Null with guardrail = null. For guardrail.version of ai/agentcore/agent and enforced_guardrail.version of account-settings/bedrock."
  type        = string
  value       = var.guardrail == null ? null : var.guardrail.publish_version ? aws_bedrock_guardrail_version.this[0].version : "DRAFT"
}

output "guardrail_policy_json" {
  description = "IAM policy for the role of an app that uses the guardrail: ApplyGuardrail, and Decrypt with the key. Null with guardrail = null. For inline_policies of security/iam/role."
  type        = string
  value       = local.guardrail_policy_json
}

output "model_arns" {
  description = "Label to the ARN of the model profile. The app uses it as the model ID. For model.id of ai/agentcore/agent."
  type        = map(string)
  value       = { for label, profile in aws_bedrock_inference_profile.this : label => profile.arn }
}

output "model_invoke_arns" {
  description = "Label to every ARN that a caller needs for bedrock:InvokeModel: the profile, and the model in each Region where it runs. For model.invoke_arns of ai/agentcore/agent, or a policy in security/iam/role."
  type        = map(list(string))
  value       = { for label, profile in aws_bedrock_inference_profile.this : label => distinct(concat([profile.arn], profile.models[*].model_arn, lookup(local.global_model_arns, label, []))) }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
