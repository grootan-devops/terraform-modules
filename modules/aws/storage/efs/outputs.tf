output "id" {
  description = "ID of the file system, fs-..."
  type        = string
  value       = aws_efs_file_system.this.id
  depends_on  = [aws_efs_mount_target.this, aws_efs_file_system_policy.this]
}

output "arn" {
  description = "ARN of the file system, for plans of storage/backup and for policies of roles."
  type        = string
  value       = aws_efs_file_system.this.arn
}

output "dns_name" {
  description = "Name for the mount command."
  type        = string
  value       = aws_efs_file_system.this.dns_name
  depends_on  = [aws_efs_mount_target.this]
}

output "mount_target_ids" {
  description = "Zone name to the ID of its entrance."
  type        = map(string)
  value       = { for zone, target in aws_efs_mount_target.this : zone => target.id }
}

output "access_point_ids" {
  description = "Label of each access point to its ID, for the volume of a container."
  type        = map(string)
  value       = { for key, point in aws_efs_access_point.this : key => point.id }
}

output "access_point_arns" {
  description = "Label of each access point to its ARN, for file_system of compute/lambda. Ready when the entrances are."
  type        = map(string)
  value       = { for key, point in aws_efs_access_point.this : key => point.arn }
  depends_on  = [aws_efs_mount_target.this, aws_efs_file_system_policy.this]
}

output "replica_id" {
  description = "ID of the copy. Null without replica."
  type        = string
  value       = one(aws_efs_replication_configuration.this[*].destination[0].file_system_id)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
