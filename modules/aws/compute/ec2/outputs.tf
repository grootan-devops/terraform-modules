output "id" {
  description = "ID of the single server, i-..., or the name of the Auto Scaling group."
  type        = string
  value       = var.group == null ? aws_instance.this["this"].id : aws_autoscaling_group.this["this"].name
}

output "arn" {
  description = "ARN of the single server or of the Auto Scaling group. For resource_arn of network/arc, or a capacity provider of ECS."
  type        = string
  value       = var.group == null ? aws_instance.this["this"].arn : aws_autoscaling_group.this["this"].arn
}

output "private_ip" {
  description = "Private address of the single server, for records of network/route53/zone. It stays when the server is replaced. Null for a group."
  type        = string
  value       = one([for card in values(aws_network_interface.this) : card.private_ip])
}

output "public_ip" {
  description = "Fixed public address that the module made, for records of network/route53/zone. Null without one."
  type        = string
  value       = one(aws_eip.this[*].public_ip)
}

output "role_arn" {
  description = "ARN of the role of the servers, for policies of buckets, queues, keys and secrets."
  type        = string
  value       = local.role_arn
}

output "launch_template_id" {
  description = "ID of the launch template of a group. Null for a single server."
  type        = string
  value       = one([for template in values(aws_launch_template.this) : template.id])
}

output "data_disk_ids" {
  description = "Label to ID of each data disk of a single server. Empty for a group."
  type        = map(string)
  value       = { for label, volume in aws_ebs_volume.this : label => volume.id }
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
