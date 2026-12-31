output "canary_names" {
  description = "Canary key to canary name, the CanaryName dimension of its metrics."
  value       = { for key, canary in aws_synthetics_canary.this : key => canary.name }
}

output "canary_arns" {
  description = "Canary key to canary ARN."
  value       = { for key, canary in aws_synthetics_canary.this : key => canary.arn }
}

output "canary_log_group_names" {
  description = "Canary key to the log group that AWS creates for its runs. It has no end date: set the retention after the first apply, see the README."
  value       = { for key, canary in aws_synthetics_canary.this : key => try("/aws/lambda/${split(":", canary.engine_arn)[6]}", null) }
}

output "canary_runtime_versions" {
  description = "Canary key to the runtime version it uses."
  value       = { for key, canary in aws_synthetics_canary.this : key => canary.runtime_version }
}

output "canary_role_arn" {
  description = "ARN of the role that every canary of this call uses, or null without canaries. A bucket policy or key policy can name it."
  value       = var.canary_role != null ? var.canary_role.arn : one(module.canary_role[*].arn)
}

output "canary_group_arn" {
  description = "ARN of the group, or null without one."
  value       = one(aws_synthetics_group.this[*].arn)
}

output "kms_key_arn" {
  description = "ARN of the customer managed key, or null when nothing uses one."
  value       = local.kms_key_arn
}

output "app_monitor_ids" {
  description = "App monitor key to the ID (a UUID) that the code snippet in your pages needs."
  value       = { for key, monitor in aws_rum_app_monitor.this : key => monitor.app_monitor_id }
}

output "app_monitor_names" {
  description = "App monitor key to name, the application_name dimension of its metrics."
  value       = { for key, monitor in aws_rum_app_monitor.this : key => monitor.name }
}

output "app_monitor_arns" {
  description = "App monitor key to ARN."
  value       = { for key, monitor in aws_rum_app_monitor.this : key => monitor.arn }
}

output "guest_policies" {
  description = "App monitor key to an IAM policy (JSON) that lets a role send data to this app monitor, and nothing else. Put it on the guest role."
  value = {
    for key in keys(var.app_monitors) : key => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Effect   = "Allow"
        Action   = "rum:PutRumEvents"
        Resource = "arn:${local.partition}:rum:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:appmonitor/${local.rendered_name}-${key}"
      }]
    })
  }
}

output "log_group_names" {
  description = "App monitor key to the log group with the copy of its events. Only monitors with copy_to_logs."
  value       = { for key, monitor in aws_rum_app_monitor.this : key => monitor.cw_log_group if var.app_monitors[key].copy_to_logs }
}

output "alarm_arns" {
  description = "Alarm key (<canary>_failing, <app monitor>_js_errors, <app monitor>_http_5xx) to alarm ARN. Empty when alarms.create is false."
  value       = module.alarms.alarm_arns
}
