output "filter_arns" {
  description = "ARN of each filters entry, by key."
  type        = map(string)
  value       = { for key, filter in aws_inspector2_filter.this : key => filter.arn }
}
