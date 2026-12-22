output "id" {
  description = "ARN of the behavior graph this instance created. null when graph.create = false."
  value       = one(aws_detective_graph.this[*].graph_arn)
}

output "arn" {
  description = "ARN of the behavior graph this instance created. null when graph.create = false."
  value       = one(aws_detective_graph.this[*].graph_arn)
}

output "name" {
  description = "Rendered name <application>-<environment>-<name>, used as the graph's Name tag."
  value       = local.rendered_name
}

output "graph_arn" {
  description = "ARN of the graph this instance administers: the created graph, or the graph_arn input. null when neither is set. Pass it to member-side instances as invitation.graph_arn."
  value       = local.graph_arn
}

output "member_statuses" {
  description = "Map of member account ID to membership status. {} when members is empty."
  value       = { for id, member in aws_detective_member.this : id => member.status }
}

output "organization_admin_account_id" {
  description = "Account designated as the Detective administrator for the organization. null when organization.admin_account_id is not set."
  value       = one(aws_detective_organization_admin_account.this[*].account_id)
}

output "organization_auto_enable" {
  description = "Whether new organization accounts are enabled as members automatically. null when organization.auto_enable is null (the setting is not managed)."
  value       = one(aws_detective_organization_configuration.this[*].auto_enable)
}

output "invitation_accepted" {
  description = "true when this instance accepts an invitation (invitation.accept = true)."
  value       = length(aws_detective_invitation_accepter.this) > 0
}
