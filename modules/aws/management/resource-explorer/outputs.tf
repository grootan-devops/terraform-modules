output "index_arn" {
  description = "ARN of the index in the Region of the provider. Null when index_type is null."
  type        = string
  value       = one(aws_resourceexplorer2_index.this[*].arn)
}

output "other_index_arns" {
  description = "Region to the ARN of its index, for other_regions."
  type        = map(string)
  value       = { for region, index in aws_resourceexplorer2_index.other_region : region => index.arn }
}

output "view_arns" {
  description = "Label of each view to its ARN. For searches, for IAM policies, and for shares of security/ram."
  type        = map(string)
  value       = { for key, view in aws_resourceexplorer2_view.this : key => view.arn }
}
