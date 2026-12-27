resource "aws_eks_pod_identity_association" "app" {
  for_each = var.apps

  cluster_name         = aws_eks_cluster.this.name
  namespace            = each.value.namespace
  service_account      = each.value.service_account
  role_arn             = each.value.role == null ? module.app_role[each.key].arn : each.value.role.arn
  target_role_arn      = each.value.target_role_arn
  disable_session_tags = !each.value.session_tags
  tags                 = local.tags
}

resource "aws_eks_pod_identity_association" "autoscaler" {
  count = var.cluster_autoscaler == null ? 0 : 1

  cluster_name    = aws_eks_cluster.this.name
  namespace       = var.cluster_autoscaler.namespace
  service_account = var.cluster_autoscaler.service_account
  role_arn        = module.autoscaler_role[0].arn
  tags            = local.tags
}
