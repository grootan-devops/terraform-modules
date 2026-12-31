output "arn" {
  description = "ARN of the behavior graph. Null when enabled is false. A member account needs it to accept an invitation."
  type        = string
  value       = one(aws_detective_graph.this[*].graph_arn)
}
