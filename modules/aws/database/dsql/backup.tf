resource "aws_backup_selection" "this" {
  count = var.backup == null ? 0 : 1

  name         = "${local.short_name}-dsql"
  plan_id      = var.backup.plan_id
  iam_role_arn = var.backup.role_arn
  resources    = [aws_dsql_cluster.this.arn]
}
