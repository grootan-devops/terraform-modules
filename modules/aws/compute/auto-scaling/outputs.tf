output "id" {
  description = "ID of the scalable target, as set by the provider."
  value       = aws_appautoscaling_target.this.id
}

output "arn" {
  description = "ARN of the scalable target."
  value       = aws_appautoscaling_target.this.arn
}

output "name" {
  description = "Rendered base name <application>-<environment>-<name>. The scalable target has no name; this is the prefix of every policy name."
  value       = local.rendered_name
}

output "target_id" {
  description = "ID of the scalable target. Same value as id."
  value       = aws_appautoscaling_target.this.id
}

output "policy_arns" {
  description = "Map of policy key to scaling policy ARN. Empty when no policies are set."
  value       = { for key, policy in aws_appautoscaling_policy.this : key => policy.arn }
}

output "policy_alarm_arns" {
  description = "Map of policy key to the list of CloudWatch alarm ARNs that Application Auto Scaling created and manages for that policy. Empty when no policies are set."
  value       = { for key, policy in aws_appautoscaling_policy.this : key => policy.alarm_arns }
}

output "scheduled_action_arns" {
  description = "Map of scheduled action name to ARN. Empty when no scheduled actions are set."
  value       = { for key, action in aws_appautoscaling_scheduled_action.this : key => action.arn }
}
