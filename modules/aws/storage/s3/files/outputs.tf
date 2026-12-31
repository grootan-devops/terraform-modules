output "id" {
  description = "ID of the file system, fs-..., for the mount command. Ready when the entrances and the policy are."
  type        = string
  value       = aws_s3files_file_system.this.id
  depends_on  = [aws_s3files_mount_target.this, aws_s3files_file_system_policy.this]
}

output "arn" {
  description = "ARN of the file system, for the volume of a container and for policies of roles. Ready when the entrances and the policy are."
  type        = string
  value       = aws_s3files_file_system.this.arn
  depends_on  = [aws_s3files_mount_target.this, aws_s3files_file_system_policy.this]
}

output "mount_target_ids" {
  description = "Zone name to the ID of its entrance."
  type        = map(string)
  value       = { for zone, target in aws_s3files_mount_target.this : zone => target.id }
}

output "access_point_ids" {
  description = "Label of each access point to its ID, for the mount command."
  type        = map(string)
  value       = { for key, point in aws_s3files_access_point.this : key => point.id }
}

output "access_point_arns" {
  description = "Label of each access point to its ARN, for file_system of compute/lambda. Ready when the entrances and the policy are."
  type        = map(string)
  value       = { for key, point in aws_s3files_access_point.this : key => point.arn }
  depends_on  = [aws_s3files_mount_target.this, aws_s3files_file_system_policy.this]
}

output "reader_policy_json" {
  description = "IAM policy for a role that mounts the files and reads them, also big files directly from the bucket. Attach it with inline_policies of security/iam/role."
  type        = string
  value       = local.access_policy_json.reader
}

output "writer_policy_json" {
  description = "IAM policy for a role that mounts, reads and writes the files. It includes what reader_policy_json allows."
  type        = string
  value       = local.access_policy_json.writer
}

output "sync_role_arn" {
  description = "ARN of the role with which AWS copies between bucket and file system. A bucket policy or key policy that names roles must allow it."
  type        = string
  value       = local.sync_role_arn
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
