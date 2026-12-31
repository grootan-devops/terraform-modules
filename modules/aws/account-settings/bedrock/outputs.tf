output "log_group_name" {
  description = "Log group with the logs of model calls, for observability/cloudwatch/export. Null while they do not go to CloudWatch."
  type        = string
  value       = one(module.log_group[*].name)
}

output "log_role_arn" {
  description = "Role that the module made for Bedrock to write the logs, for a key policy or bucket policy that names it. Null with your own role and without CloudWatch."
  type        = string
  value       = one(module.role[*].arn)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
