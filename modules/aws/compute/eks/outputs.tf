output "id" {
  description = "Name of the cluster, for kubectl, a pipeline and other modules. Ready when the nodes and the main add-ons are."
  type        = string
  value       = aws_eks_cluster.this.name
  depends_on  = [aws_eks_node_group.this, aws_eks_addon.main, aws_eks_access_policy_association.this]
}

output "arn" {
  description = "ARN of the cluster, for resource_arn of network/arc and for a pipeline."
  type        = string
  value       = aws_eks_cluster.this.arn
}

output "endpoint" {
  description = "Address of the Kubernetes API, for the Kubernetes and Helm providers."
  type        = string
  value       = aws_eks_cluster.this.endpoint
}

output "certificate_authority" {
  description = "Certificate of the Kubernetes API in base64, for the Kubernetes and Helm providers."
  type        = string
  value       = aws_eks_cluster.this.certificate_authority[0].data
}

output "cluster_security_group_id" {
  description = "Security group of the control plane, nodes and pods, for rules of databases, file systems and load balancers."
  type        = string
  value       = local.cluster_security_group_id
}

output "oidc_issuer_url" {
  description = "Issuer of the cluster, for security/iam/identity-provider, when an app cannot use Pod Identity."
  type        = string
  value       = aws_eks_cluster.this.identity[0].oidc[0].issuer
}

output "node_role_arn" {
  description = "ARN of the role of the nodes, for policies of repositories in other accounts."
  type        = string
  value       = local.node_role_arn
}

output "app_role_arns" {
  description = "Label of each app to the ARN of its role, for policies of buckets, queues and keys."
  type        = map(string)
  value       = { for label, association in aws_eks_pod_identity_association.app : label => association.role_arn }
}

output "addon_role_arns" {
  description = "Add-on to the ARN of its role, for policies of buckets, file systems and keys."
  type        = map(string)
  value       = { for key, role in module.addon_role : key => role.arn }
}

output "autoscaling_group_names" {
  description = "Name of each node group to its Auto Scaling group, for alarms of your own."
  type        = map(string)
  value       = { for name, group in aws_eks_node_group.this : name => one(flatten(group.resources[*].autoscaling_groups[*].name)) }
}

output "argocd_url" {
  description = "Page of Argo CD. Null without capabilities.argocd."
  type        = string
  value       = try(aws_eks_capability.this["argocd"].configuration[0].argo_cd[0].server_url, null)
}

output "alarm_arns" {
  description = "Alarm key to alarm ARN, for a composite alarm. Empty when alarms are off."
  type        = map(string)
  value       = module.alarms.alarm_arns
}
