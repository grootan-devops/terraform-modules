output "id" {
  description = "ID of the ECS cluster."
  value       = aws_ecs_cluster.this.id
}

output "arn" {
  description = "ARN of the ECS cluster."
  value       = aws_ecs_cluster.this.arn
}

output "name" {
  description = "Name of the ECS cluster (<application>-<environment>-<name>)."
  value       = aws_ecs_cluster.this.name
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key, read back from the key data source."
  value       = data.aws_kms_key.this.arn
}

output "capacity_provider_names" {
  description = "Capacity providers associated with the cluster."
  value       = local.capacity_providers
}

output "service_names" {
  description = "Map of service key to ECS service name."
  value       = { for key, service in aws_ecs_service.this : key => service.name }
}

output "service_arns" {
  description = "Map of service key to ECS service ARN."
  value       = { for key, service in aws_ecs_service.this : key => service.id }
}

output "task_definition_arns" {
  description = "Map of service key to task definition ARN (includes the revision)."
  value       = { for key, definition in aws_ecs_task_definition.this : key => definition.arn }
}

output "task_role_arns" {
  description = "Map of service key to task role ARN. Feed these to other modules (for example integration/sqs event_sources)."
  value       = { for key, role in aws_iam_role.task : key => role.arn }
}

output "execution_role_arns" {
  description = "Map of service key to task execution role ARN."
  value       = { for key, role in aws_iam_role.execution : key => role.arn }
}

output "security_group_ids" {
  description = "Map of service key to security group ID."
  value       = { for key, group in aws_security_group.this : key => group.id }
}

output "log_group_names" {
  description = "Map of log group key (exec or a service key) to name."
  value = merge(
    { for key, group in aws_cloudwatch_log_group.service : key => group.name },
    { exec = aws_cloudwatch_log_group.exec["this"].name },
  )
}

output "log_group_arns" {
  description = "Map of log group key (exec or a service key) to ARN."
  value = merge(
    { for key, group in aws_cloudwatch_log_group.service : key => group.arn },
    { exec = aws_cloudwatch_log_group.exec["this"].arn },
  )
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
