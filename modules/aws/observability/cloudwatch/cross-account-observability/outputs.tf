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

output "log_receiver_arns" {
  description = "Label of log_receivers to the ARN of its destination. The other accounts use it as destination_arn in subscription_filters of observability/cloudwatch/log-group."
  type        = map(string)
  value       = { for label, destination in aws_cloudwatch_log_destination.this : label => destination.arn }
  depends_on  = [aws_cloudwatch_log_destination_policy.this]
}

output "central_log_rule_arns" {
  description = "Label of central_logs to the ARN of its rule."
  type        = map(string)
  value       = { for label, rule in aws_observabilityadmin_centralization_rule_for_organization.this : label => rule.rule_arn }
}
