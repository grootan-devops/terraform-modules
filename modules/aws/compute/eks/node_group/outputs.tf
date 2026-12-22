output "id" {
  description = "Node group ID, <cluster name>:<node group name>."
  value       = aws_eks_node_group.this.id
}

output "arn" {
  description = "ARN of the node group."
  value       = aws_eks_node_group.this.arn
}

output "name" {
  description = "Node group name (the rendered name)."
  value       = aws_eks_node_group.this.node_group_name
}

output "kms_key_arn" {
  description = "ARN of the KMS key that encrypts the node root volumes (read back from the key lookup)."
  value       = data.aws_kms_key.this.arn
}

output "role_arn" {
  description = "ARN of the node IAM role."
  value       = module.node_role.arn
}

output "autoscaling_group_name" {
  description = "Name of the Auto Scaling group that EKS created for the node group."
  value       = local.asg_name
}

output "launch_template_id" {
  description = "ID of the launch template the node group uses."
  value       = aws_launch_template.this.id
}

output "launch_template_latest_version" {
  description = "Latest version number of the launch template."
  value       = aws_launch_template.this.latest_version
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
