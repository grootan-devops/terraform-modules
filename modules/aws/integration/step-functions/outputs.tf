output "id" {
  description = "ID of the state machine, which is its ARN."
  type        = string
  value       = aws_sfn_state_machine.this.id
}

output "arn" {
  description = "ARN of the state machine. An execution that starts with it runs the newest definition. Pass it to what starts the workflow, such as integration/eventbridge/scheduler."
  type        = string
  value       = aws_sfn_state_machine.this.arn
}

output "alias_arns" {
  description = "Alias to its ARN. Start the workflow with one of them, so that an alias decides which version runs. Empty without aliases."
  type        = map(string)
  value       = { for name, alias in aws_sfn_alias.this : name => alias.arn }
}

output "version_arn" {
  description = "ARN of the newest published version. Its last number goes into other_version or version of an alias. null when no version is published."
  type        = string
  value       = local.publish ? aws_sfn_state_machine.this.state_machine_version_arn : null
}

output "role_arn" {
  description = "ARN of the role that the workflow uses, for the policy of a bucket, key or role in another account."
  type        = string
  value       = local.role_arn
}

output "start_policy_json" {
  description = "IAM policy that starts this workflow, also through its versions and aliases. For inline_policies of security/iam/role."
  type        = string
  value       = jsonencode(local.start_policy)
}

output "activity_arns" {
  description = "Activity to its ARN, for the definition and for the worker. Empty without activities."
  type        = map(string)
  value       = { for name, activity in aws_sfn_activity.this : name => activity.arn }
}

output "worker_policy_json" {
  description = "IAM policy for the worker that takes tasks from the activities. For inline_policies of security/iam/role. null without activities."
  type        = string
  value       = length(var.activities) == 0 ? null : jsonencode(local.worker_policy)
}

output "log_group_arn" {
  description = "ARN of the log group, for example for observability/cloudwatch/export. null without execution_logs."
  type        = string
  value       = one(module.log_group[*].arn)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for example for rollback alarms of management/appconfig. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
