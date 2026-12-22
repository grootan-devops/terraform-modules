output "id" {
  description = "File system ID (fs-...). Pass it to the mount helper and to EKS, ECS or Lambda file system settings."
  value       = aws_s3files_file_system.this.id
}

output "arn" {
  description = "File system ARN."
  value       = aws_s3files_file_system.this.arn
}

output "name" {
  description = "File system name: <application>-<environment>-<name>, the Name tag."
  value       = aws_s3files_file_system.this.tags["Name"]
}

output "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the file system, read back from the key. Never null."
  value       = data.aws_kms_key.this.arn
}

output "role_arn" {
  description = "ARN of the service role S3 Files assumes to synchronize with the bucket. Do not modify the role; the bucket policy and any SCP must not deny it."
  value       = module.service_role.arn
}

output "mount_target_ids" {
  description = "Map of network.mount_targets key to mount target ID. Empty when no mount target is set."
  value       = { for key, mount_target in aws_s3files_mount_target.this : key => mount_target.id }
}

output "access_point_ids" {
  description = "Map of access_points key to access point ID. Empty when no access point is set."
  value       = { for key, access_point in aws_s3files_access_point.this : key => access_point.id }
}

output "access_point_arns" {
  description = "Map of access_points key to access point ARN. Empty when no access point is set."
  value       = { for key, access_point in aws_s3files_access_point.this : key => access_point.arn }
}

output "client_policy_json" {
  description = "Map of access level (read, write, root) to an IAM identity policy JSON for a mounting role: the S3 Files client actions on this file system, s3:GetObject and s3:GetObjectVersion on the file system's objects, and s3:ListBucket on the bucket. Attach it to each client role; the module attaches nothing."
  value       = local.client_policies
}

output "alarm_arns" {
  description = "Map of alarm key to alarm ARN. Empty when alarms are off."
  value       = module.alarms.alarm_arns
}
