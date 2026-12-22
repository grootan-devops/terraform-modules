# The admin password is managed by Redshift in Secrets Manager. No password is set here, so none
# reaches state. The secret is encrypted with the same key as the namespace.
resource "aws_redshiftserverless_namespace" "this" {
  namespace_name = local.rendered_name
  db_name        = var.db_name

  admin_username                   = var.admin_username
  manage_admin_password            = true
  admin_password_secret_kms_key_id = data.aws_kms_key.this.arn
  kms_key_id                       = data.aws_kms_key.this.arn
  iam_roles                        = var.iam_role_arns
  default_iam_role_arn             = var.default_iam_role_arn
  log_exports                      = var.log_exports

  tags = merge(local.tags, { Name = local.rendered_name })

  lifecycle {
    precondition {
      condition     = var.default_iam_role_arn == null || contains(var.iam_role_arns, var.default_iam_role_arn)
      error_message = "default_iam_role_arn ${coalesce(var.default_iam_role_arn, "null")} must be one of iam_role_arns ${jsonencode(var.iam_role_arns)}."
    }
  }
}
