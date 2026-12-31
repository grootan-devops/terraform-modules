output "document_names" {
  description = "Key of each document to its name. Pass it to patching.hooks of security/ssm/patching, or to a service that runs a document."
  type        = map(string)
  value       = { for key, document in aws_ssm_document.this : key => document.name }
}

output "document_arns" {
  description = "Key of each document to its ARN. Pass them to security/ram to share documents with other accounts, or to patching.calendars of security/ssm/patching."
  type        = map(string)
  value       = { for key, document in aws_ssm_document.this : key => document.arn }
}

output "association_ids" {
  description = "Key of each association to its ID."
  type        = map(string)
  value       = { for key, association in aws_ssm_association.this : key => association.association_id }
}

output "maintenance_window_ids" {
  description = "Key of each maintenance window to its ID."
  type        = map(string)
  value       = { for key, window in aws_ssm_maintenance_window.this : key => window.id }
}

output "role_arns" {
  description = "ARN of the role of the maintenance windows (maintenance_window) and of the runbooks (automation), as far as they are in use. For key policies and resource policies."
  type        = map(string)
  value = merge(
    length(local.window_tasks) == 0 ? {} : { maintenance_window = local.window_role_arn },
    local.automation_role_in_use ? { automation = local.automation_role_arn } : {},
  )
}

output "node_policy_json" {
  description = "What the role of the nodes needs besides AmazonSSMManagedInstanceCore: the log group of the tasks, the S3 places of the output and the keys of these buckets. For inline_policies of security/iam/role. Null when nothing is needed."
  type        = string
  value       = local.node_policy_needed ? jsonencode({ Version = "2012-10-17", Statement = local.node_statements }) : null
}
