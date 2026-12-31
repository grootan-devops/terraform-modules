output "id" {
  description = "ID of the cluster, the same as its ARN."
  type        = string
  value       = "arn:${trimprefix(local.cluster.id, "arn:")}"
  depends_on  = [aws_ecs_cluster_capacity_providers.this]
}

output "arn" {
  description = "ARN of the cluster, for existing_cluster of a second call. Ready when the capacity providers are attached."
  type        = string
  value       = "arn:${trimprefix(local.cluster.arn, "arn:")}"
  depends_on  = [aws_ecs_cluster_capacity_providers.this]
}

output "name" {
  description = "Name of the cluster, for the start script of own servers in compute/ec2. Ready before the capacity providers."
  type        = string
  value       = var.existing_cluster == null ? one(aws_ecs_cluster.this[*].name) : local.cluster.name
}

output "cluster_details" {
  description = "Capacity providers and shell log of the cluster, for cluster_details of a second call. Ready when they are attached and the daemons are there."
  type = object({
    capacity_providers = map(object({ name = string, runs_on = string }))
    shell_logs         = object({ log_group_arn = string, kms_key_arn = string })
  })
  value      = { capacity_providers = local.capacity_providers, shell_logs = local.shell_logs }
  depends_on = [aws_ecs_cluster_capacity_providers.this, aws_ecs_daemon.this]
}

output "infrastructure_role_arn" {
  description = "ARN of the role that starts managed servers, for the policy of the default EBS key. Null without managed_servers."
  type        = string
  value       = length(var.managed_servers) > 0 ? local.infrastructure_role_arn : null
}

output "daemon_role_arns" {
  description = "Label of each daemon to the role of its code, for policies of buckets, queues and keys."
  type        = map(string)
  value       = local.daemon_role_arns
}

output "service_arns" {
  description = "Service label to its ARN, for policies, such as ecs:ExecuteCommand of the people who may open a shell."
  type        = map(string)
  value       = { for label, service in local.services : label => service.arn }
}

output "service_names" {
  description = "Service label to its name in AWS, for your pipeline and for dashboards."
  type        = map(string)
  value       = { for label, service in local.services : label => service.name }
}

output "task_definition_arns" {
  description = "Service label to the version of its task definition that Terraform made last. With release.managed_by = pipeline another one can be running. Its name without the version is the same as in service_names."
  type        = map(string)
  value       = { for label, definition in aws_ecs_task_definition.this : label => definition.arn }
}

output "role_arns" {
  description = "Service label to the role of its code, for policies of storage/s3, integration/sqs, security/kms and other apps."
  type        = map(string)
  value       = local.role_arns
}

output "execution_role_arns" {
  description = "Service label to the role that starts its containers, for policies of image repositories in other accounts."
  type        = map(string)
  value       = local.execution_role_arns
}

output "release_role_arns" {
  description = "Service label to the role that ECS uses for its EBS volumes, listener rules, VPC Lattice and hooks, for policies of keys and functions. Only services that use one of them."
  type        = map(string)
  value       = local.service_infrastructure_role_arns
}

output "deployer_role_arns" {
  description = "Service label to the role for its pipeline. Only services with deployer."
  type        = map(string)
  value       = { for label, role in module.deployer_role : label => role.arn }
}

output "log_group_names" {
  description = "Service label to its log group, for observability/cloudwatch/export. Only services with logs.create."
  type        = map(string)
  value       = { for label, group in module.log_group : label => group.name }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
