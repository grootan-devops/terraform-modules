output "job_queue_arns" {
  description = "Label of each queue to its ARN, for the app or state machine that starts jobs. Ready when the environments are."
  type        = map(string)
  value       = { for label, queue in aws_batch_job_queue.this : label => queue.arn }
}

output "job_definition_arns" {
  description = "Label of each job definition to its ARN without the revision, which always means the newest one. For the app or state machine that starts jobs."
  type        = map(string)
  value       = { for label, definition in aws_batch_job_definition.this : label => definition.arn_prefix }
}

output "job_role_arns" {
  description = "Label of each job on fargate or ec2 to the role of its code, for policies of buckets, queues and keys."
  type        = map(string)
  value       = local.job_role_arns
}

output "execution_role_arn" {
  description = "ARN of the role that starts the containers, for policies of image repositories in other accounts. Null without jobs on fargate or ec2."
  type        = string
  value       = local.execution_role_arn
}

output "submit_policy_json" {
  description = "IAM policy that starts the jobs of this module and reads their state. For inline_policies of compute/lambda, compute/ec2 and security/iam/role. Null without a queue and a job definition."
  type        = string
  value       = length(var.job_queues) > 0 && length(var.job_definitions) > 0 ? jsonencode({ Version = "2012-10-17", Statement = local.submit_statements }) : null
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
