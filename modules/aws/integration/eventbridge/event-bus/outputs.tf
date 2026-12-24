output "id" {
  description = "ARN of the bus again: AWS uses it as the ID."
  type        = string
  value       = local.bus_arn
}

output "arn" {
  description = "ARN of the bus with the part that AWS adds at the end. Publishers need the whole ARN, and so does existing_bus in another account."
  type        = string
  value       = local.bus_arn
}

output "publisher_policy_json" {
  description = "Rights to publish to this bus and to use its key. For inline_policies of security/iam/role."
  type        = string
  value       = jsonencode({ Version = "2012-10-17", Statement = local.publisher_statements })
}

output "role_arn" {
  description = "ARN of the role that delivers events, for the key policy of an encrypted target. Null without subscribers and without role."
  type        = string
  value       = local.role_arn
}

output "alarm_arns" {
  description = "ARN of each alarm by key, for a composite alarm. Empty while alarms.create is false."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
