output "target_ids" {
  description = "ID of each targets entry, by key. Pass one to sessions target_id, also in an account that the target is shared with."
  type        = map(string)
  value       = { for key, target in aws_ec2_traffic_mirror_target.this : key => target.id }
}

output "target_arns" {
  description = "ARN of each targets entry, by key. Pass them to resource_arns of security/ram to share a target."
  type        = map(string)
  value       = { for key, target in aws_ec2_traffic_mirror_target.this : key => target.arn }
}

output "filter_ids" {
  description = "ID of each filters entry, by key. Pass one to sessions filter_id of another call."
  type        = map(string)
  value       = { for key, filter in aws_ec2_traffic_mirror_filter.this : key => filter.id }
  depends_on  = [aws_ec2_traffic_mirror_filter_rule.this]
}

output "session_ids" {
  description = "ID of each sessions entry, by key."
  type        = map(string)
  value       = { for key, session in aws_ec2_traffic_mirror_session.this : key => session.id }
}

output "alarm_arns" {
  description = "ARN of each alarm by key. Empty while alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
