output "id" {
  description = "ID of the pipeline, which is its ARN."
  type        = string
  value       = module.workflow.id
}

output "arn" {
  description = "ARN of the pipeline, for the pipeline trigger or a pipeline step of another call, and for apps that start it."
  type        = string
  value       = module.workflow.arn
}

output "role_arn" {
  description = "ARN of the role of the workflow, for the policy of a key, topic or queue that names roles."
  type        = string
  value       = module.workflow.role_arn
}

output "start_policy_json" {
  description = "IAM policy for an app, a person or a CI job that starts the pipeline and looks at the runs. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = module.workflow.start_policy_json
}

output "approver_policy_json" {
  description = "IAM policy for who answers approval steps. AWS cannot limit it to one pipeline: the secret token in the message is the limit. Attach it with inline_policies of security/iam/role. Null without approval steps."
  type        = string
  value = one([for asks in [length(local.by_kind.approval) > 0] : jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Sid = "AnswerApprovals", Effect = "Allow", Action = ["states:SendTaskFailure", "states:SendTaskSuccess"], Resource = ["*"] }]
  }) if asks])
}

output "query_workgroup_name" {
  description = "Name of the Athena workgroup of the query section, for dashboards and drivers. Null without it."
  type        = string
  value       = one(module.query[*].name)
}

output "query_user_policy_json" {
  description = "IAM policy for people and apps that query the results in this workgroup. Attach it with inline_policies of security/iam/role. Null without the query section."
  type        = string
  value       = one(module.query[*].user_policy_json)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN of the runs, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.workflow.alarm_arns
}
