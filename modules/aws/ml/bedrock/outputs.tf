output "id" {
  description = "Guardrail ID. The guardrail is always created and is the module's primary resource."
  value       = aws_bedrock_guardrail.this.guardrail_id
}

output "arn" {
  description = "Guardrail ARN."
  value       = aws_bedrock_guardrail.this.guardrail_arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, used for the guardrail and the knowledge base."
  value       = local.rendered_name
}

output "guardrail_version" {
  description = "Published guardrail version, or null when guardrail.create_version is false. Invoke with this version rather than DRAFT in production."
  value       = try(aws_bedrock_guardrail_version.this["this"].version, null)
}

output "knowledge_base_id" {
  description = "Knowledge base ID. Null when knowledge_base.create is false."
  value       = local.knowledge_base != null ? local.knowledge_base.id : null
}

output "knowledge_base_arn" {
  description = "Knowledge base ARN. Null when knowledge_base.create is false."
  value       = local.knowledge_base != null ? local.knowledge_base.arn : null
}

output "data_source_id" {
  description = "Data source ID of the S3 source. Null when knowledge_base.create is false."
  value       = try(aws_bedrockagent_data_source.this["this"].data_source_id, null)
}

output "invocation_log_group_name" {
  description = "Invocation log group name. Null when invocation_logging.create is false."
  value       = try(module.invocation_log_group["this"].name, null)
}

output "invocation_log_group_arn" {
  description = "Invocation log group ARN. Null when invocation_logging.create is false."
  value       = try(module.invocation_log_group["this"].arn, null)
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}
