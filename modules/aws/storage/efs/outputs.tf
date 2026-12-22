output "id" {
  description = "File system ID (fs-...)."
  value       = aws_efs_file_system.this.id
}

output "arn" {
  description = "File system ARN. Pass it to storage/backup selections to back up into your own vault."
  value       = aws_efs_file_system.this.arn
}

output "name" {
  description = "Rendered name <application>-<environment>-<name> (the file system Name tag)."
  value       = local.rendered_name
}

output "kms_key_arn" {
  description = "The caller's KMS key that encrypts the file system, read back by the inline key check. Never null."
  value       = data.aws_kms_key.this.arn
}

output "dns_name" {
  description = "File system DNS name (<fs-id>.efs.<region>.amazonaws.com). Resolves to the mount target in the client's AZ, so the client's AZ needs a mount target."
  value       = aws_efs_file_system.this.dns_name
}

output "endpoint" {
  description = "Same value as dns_name (standard baseline output name)."
  value       = aws_efs_file_system.this.dns_name
}

output "mount_target_ids" {
  description = "Map of network.subnets label to mount target ID."
  value       = { for label, mount_target in aws_efs_mount_target.this : label => mount_target.id }
}

output "access_point_ids" {
  description = "Map of access point key to access point ID (fsap-...). Empty when access_points is empty."
  value       = { for key, access_point in aws_efs_access_point.this : key => access_point.id }
}

output "access_point_arns" {
  description = "Map of access point key to access point ARN. Empty when access_points is empty."
  value       = { for key, access_point in aws_efs_access_point.this : key => access_point.arn }
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = var.alarms.create ? module.alarms[0].alarm_arns : {}
}
