output "id" {
  description = "Auto Scaling group ID (equals the group name). The group is the module's primary resource."
  value       = aws_autoscaling_group.this.id
}

output "arn" {
  description = "Auto Scaling group ARN."
  value       = aws_autoscaling_group.this.arn
}

output "name" {
  description = "Auto Scaling group name: <application>-<environment>-<name>."
  value       = aws_autoscaling_group.this.name
}

output "autoscaling_group_name" {
  description = "Auto Scaling group name (same value as name). Contract for management/auto-scaling policies and schedules."
  value       = aws_autoscaling_group.this.name
}

output "autoscaling_group_arn" {
  description = "Auto Scaling group ARN (same value as arn)."
  value       = aws_autoscaling_group.this.arn
}

output "launch_template_id" {
  description = "Launch template ID."
  value       = aws_launch_template.this.id
}

output "launch_template_arn" {
  description = "Launch template ARN."
  value       = aws_launch_template.this.arn
}

output "launch_template_latest_version" {
  description = "Numbered launch template version the group is pinned to (known after apply)."
  value       = aws_launch_template.this.latest_version
}

output "role_arn" {
  description = "ARN of the instance role: the role this module created, or the existing role named in instance_profile.role_name."
  value       = local.role_arn
}

output "role_name" {
  description = "Name of the instance role."
  value       = local.role_name
}

output "instance_profile_arn" {
  description = "Instance profile ARN."
  value       = aws_iam_instance_profile.this.arn
}

output "instance_profile_name" {
  description = "Instance profile name: <application>-<environment>-<name>."
  value       = aws_iam_instance_profile.this.name
}

output "security_group_id" {
  description = "ID of the module's instance security group. null when security_group.create = false."
  value       = one(aws_security_group.this[*].id)
}

output "ami_id" {
  description = "AMI ID the launch template uses (image.id, or the value of image.ssm_parameter_name resolved at plan)."
  value       = local.resolved_ami_id
}

output "kms_key_arn" {
  description = "ARN of the caller's KMS key that encrypts the volumes, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create = false."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}

output "backup_plan_arn" {
  description = "ARN of the AWS Backup plan. null when backup.create = false."
  value       = var.backup.create ? module.backup[0].backup_plan_arn : null
}

output "backup_vault_arn" {
  description = "ARN of the backup vault (created or existing). null when backup.create = false."
  value       = var.backup.create ? module.backup[0].vault_arn : null
}

output "backup_tag" {
  description = "Tag { key, value } that the launch template puts on every volume and that the backup selection matches. null when backup.create = false."
  value       = local.backup_tag
}
