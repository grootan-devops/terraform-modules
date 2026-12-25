output "id" {
  description = "ID of the knowledge base, for API calls and a target of ai/agentcore/gateway."
  type        = string
  value       = aws_bedrockagent_knowledge_base.this.id
}

output "arn" {
  description = "ARN of the knowledge base, for a target of ai/agentcore/gateway. It waits for the rights of shared_with."
  type        = string
  value       = aws_bedrockagent_knowledge_base.this.arn
  depends_on  = [aws_cloudcontrolapi_resource.policy]
}

output "type" {
  description = "managed or vector. ai/agentcore/gateway takes only managed."
  type        = string
  value       = var.type
}

output "data_source_ids" {
  description = "Label to the ID of each data source. A sync needs it: pass it to integration/eventbridge/scheduler, a function or a pipeline."
  type        = map(string)
  value       = { for label, source in aws_bedrockagent_data_source.this : label => source.data_source_id }
}

output "retrieve_policy_json" {
  description = "IAM policy that searches this knowledge base. For inline_policies of security/iam/role."
  type        = string
  value       = jsonencode(local.retrieve_policy)
}

output "role_arn" {
  description = "Role of the knowledge base. Pass it to the policy of a bucket in another account, to the key policy of a bucket or secret, and to writer_arns of analytics/opensearch/serverless."
  type        = string
  value       = local.role_arn
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
