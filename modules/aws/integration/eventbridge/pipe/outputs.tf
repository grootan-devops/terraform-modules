output "id" {
  description = "Name of the pipe: AWS uses it as the ID."
  type        = string
  value       = aws_pipes_pipe.this.id
}

output "arn" {
  description = "ARN of the pipe."
  type        = string
  value       = aws_pipes_pipe.this.arn
}

output "role_arn" {
  description = "ARN of the role of the pipe, for the policy of a queue, topic, secret or key that must allow it."
  type        = string
  value       = var.role == null ? try(module.pipe_role[0].arn, null) : var.role.arn
}

output "alarm_arns" {
  description = "ARN of each alarm by key, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
