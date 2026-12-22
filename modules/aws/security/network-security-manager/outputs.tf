output "scope_arns" {
  description = "Map of scope key to scope ARN."
  value       = { for key, s in aws_networksecuritymanager_scope.this : key => s.arn }
}

output "rule_arns" {
  description = "Map of rule key to rule ARN."
  value       = { for key, r in aws_networksecuritymanager_rule.this : key => r.arn }
}

output "template_arns" {
  description = "Map of template key to template ARN."
  value       = { for key, t in aws_networksecuritymanager_template.this : key => t.arn }
}

output "policy_arns" {
  description = "Map of policy key to policy ARN."
  value       = { for key, p in aws_networksecuritymanager_policy.this : key => p.arn }
}

output "deployment_arns" {
  description = "Map of deployment key to deployment ARN."
  value       = { for key, d in aws_networksecuritymanager_deployment.this : key => d.arn }
}
