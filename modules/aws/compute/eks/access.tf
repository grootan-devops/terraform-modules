resource "aws_eks_access_entry" "this" {
  for_each = var.access

  cluster_name      = aws_eks_cluster.this.name
  principal_arn     = each.value.principal_arn
  kubernetes_groups = each.value.kubernetes_groups
  user_name         = each.value.user_name
  type              = "STANDARD"
  tags              = local.tags
}

resource "aws_eks_access_policy_association" "this" {
  for_each = local.access_permissions

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.this[each.value.label].principal_arn
  policy_arn    = "arn:${local.partition}:eks::aws:cluster-access-policy/${local.permission_policies[each.value.permission]}"

  access_scope {
    type       = length(each.value.namespaces) > 0 ? "namespace" : "cluster"
    namespaces = length(each.value.namespaces) > 0 ? each.value.namespaces : null
  }
}

resource "aws_eks_identity_provider_config" "this" {
  count = var.oidc_provider == null ? 0 : 1

  cluster_name = aws_eks_cluster.this.name
  tags         = local.tags

  oidc {
    identity_provider_config_name = var.oidc_provider.name
    issuer_url                    = var.oidc_provider.issuer_url
    client_id                     = var.oidc_provider.client_id
    username_claim                = var.oidc_provider.username_claim
    username_prefix               = var.oidc_provider.username_prefix
    groups_claim                  = var.oidc_provider.groups_claim
    groups_prefix                 = var.oidc_provider.groups_prefix
    required_claims               = var.oidc_provider.required_claims
  }
}
