output "policy_arns" {
  description = "Map of policy key to the resiliency policy ARN."
  value       = { for key, policy in aws_resiliencehub_resiliency_policy.this : key => policy.arn }
}

output "policy_names" {
  description = "Map of policy key to the rendered policy name <application>-<environment>-<key>."
  value       = local.policy_names
}

output "estimated_cost_tiers" {
  description = "Map of policy key to the estimated cost tier the service reports for the policy."
  value       = { for key, policy in aws_resiliencehub_resiliency_policy.this : key => policy.estimated_cost_tier }
}
