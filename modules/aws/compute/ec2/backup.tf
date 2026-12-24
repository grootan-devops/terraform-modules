resource "aws_backup_selection" "this" {
  count = var.backup == null ? 0 : 1

  name         = "${local.short_name}-ec2"
  plan_id      = var.backup.plan_id
  iam_role_arn = var.backup.role_arn
  resources    = [aws_instance.this["this"].arn]
}
