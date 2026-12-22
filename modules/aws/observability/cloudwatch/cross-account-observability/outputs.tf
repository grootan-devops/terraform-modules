output "id" {
  description = "ID of the sink (its ARN), or null when sink.create is false."
  value       = one([for sink in aws_oam_sink.this : sink.id])
}

output "arn" {
  description = "ARN of the sink, or null when sink.create is false."
  value       = one([for sink in aws_oam_sink.this : sink.arn])
}

output "name" {
  description = "Name of the sink, or null when sink.create is false."
  value       = one([for sink in aws_oam_sink.this : sink.name])
}

output "sink_arn" {
  description = "ARN of the sink. Pass it to link.sink_arn in each source account."
  value       = one([for sink in aws_oam_sink.this : sink.arn])
}

output "link_arns" {
  description = "Map of source account ID to link ARN. Empty when link.create is false. Each source account applies this module once, so the map holds the link of the account the module ran in."
  value       = { for link in aws_oam_link.this : data.aws_caller_identity.current.account_id => link.arn }
}
