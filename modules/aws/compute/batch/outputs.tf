output "compute_environment_arns" {
  description = "Map of compute environment key to ARN."
  value       = { for key, environment in aws_batch_compute_environment.this : key => environment.arn }
}

output "job_queue_arns" {
  description = "Map of job queue key to ARN."
  value       = { for key, queue in aws_batch_job_queue.this : key => queue.arn }
}

output "job_definition_arns" {
  description = "Map of job definition key to ARN (includes the revision)."
  value       = { for key, definition in aws_batch_job_definition.this : key => definition.arn }
}

output "scheduling_policy_arns" {
  description = "Map of scheduling policy key to ARN."
  value       = { for key, policy in aws_batch_scheduling_policy.this : key => policy.arn }
}

output "execution_role_arn" {
  description = "ARN of the module-created ECS task execution role used by every job definition."
  value       = aws_iam_role.execution.arn
}

output "log_group_name" {
  description = "Name of the job log group."
  value       = aws_cloudwatch_log_group.this["this"].name
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key, read back from the key data source."
  value       = data.aws_kms_key.this.arn
}
