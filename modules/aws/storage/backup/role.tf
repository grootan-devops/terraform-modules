resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "role" {
  source = "../../security/iam/role"
  count  = var.role == null && local.needs_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-backup-jobs-${terraform_data.region.output}"
  description              = "Lets AWS Backup make the backups of ${local.rendered_name}."
  tags                     = var.tags
  trusted_services         = ["backup.amazonaws.com"]
  managed_policy_arns      = local.role_policies
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = var.encryption == "customer_key" ? {
    use-key = {
      statements = {
        UseVaultKey = {
          actions   = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
          resources = [data.aws_kms_key.this[0].arn]
        }
        GrantVaultKey = {
          actions   = ["kms:CreateGrant"]
          resources = [data.aws_kms_key.this[0].arn]
          conditions = [
            { test = "Bool", variable = "kms:GrantIsForAWSResource", values = ["true"] },
            { test = "StringLike", variable = "kms:ViaService", values = ["backup.*.amazonaws.com"] },
            { test = "ForAnyValue:StringEquals", variable = "kms:EncryptionContextKeys", values = ["aws:backup:backup-vault"] },
          ]
        }
      }
    }
  } : {}
}
