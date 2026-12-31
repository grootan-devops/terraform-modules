resource "aws_backup_selection" "this" {
  count = var.backup != null ? 1 : 0

  name         = "${local.short_name}-s3"
  plan_id      = var.backup.plan_id
  iam_role_arn = var.backup.role_arn
  resources    = [aws_s3_bucket.this.arn]

  depends_on = [aws_s3_bucket_versioning.this, aws_s3_bucket_notification.this]
}
