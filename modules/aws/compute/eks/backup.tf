resource "aws_backup_selection" "this" {
  count = var.backup == null ? 0 : 1

  name         = "${local.short_name}-eks"
  plan_id      = var.backup.plan_id
  iam_role_arn = var.backup.role_arn
  resources    = [aws_eks_cluster.this.arn]
}
