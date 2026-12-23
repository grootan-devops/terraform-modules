output "sink_arn" {
  description = "ARN of the sink, ready for links. Pass it to links in the accounts that share their data. Null without a sink."
  type        = string
  value       = one(aws_oam_sink.this[*].arn)
  depends_on  = [aws_oam_sink_policy.this]
}

output "link_arns" {
  description = "ARN of each link, by its label."
  type        = map(string)
  value       = { for key, link in aws_oam_link.this : key => link.arn }
}
