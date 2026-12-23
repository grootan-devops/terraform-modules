output "group_arns" {
  description = "Label of each group to its ARN."
  type        = map(string)
  value       = { for key, group in aws_resourcegroups_group.this : key => group.arn }
}

output "group_names" {
  description = "Label of each group to its name. For Systems Manager, and other services that take a resource group."
  type        = map(string)
  value       = { for key, group in aws_resourcegroups_group.this : key => group.name }
}
