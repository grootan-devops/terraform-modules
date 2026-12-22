output "filter_ids" {
  description = "Traffic mirror filter IDs, keyed by the filters key."
  value       = { for key, filter in aws_ec2_traffic_mirror_filter.this : key => filter.id }
}

output "target_ids" {
  description = "Traffic mirror target IDs, keyed by the targets key."
  value       = { for key, target in aws_ec2_traffic_mirror_target.this : key => target.id }
}

output "session_ids" {
  description = "Traffic mirror session IDs, keyed by the sessions key."
  value       = { for key, session in aws_ec2_traffic_mirror_session.this : key => session.id }
}
