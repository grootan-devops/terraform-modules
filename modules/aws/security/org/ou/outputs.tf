output "ou_ids" {
  description = "Map of OU name to OU ID for every OU in the tree."
  value       = { for name, ou in aws_organizations_organizational_unit.this : name => ou.id }
  sensitive   = false
}

output "ou_arns" {
  description = "Map of OU name to OU ARN for every OU in the tree."
  value       = { for name, ou in aws_organizations_organizational_unit.this : name => ou.arn }
  sensitive   = false
}
