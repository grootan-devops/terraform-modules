resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

module "encryption_role" {
  source = "../../security/iam/role"
  count  = local.makes_role ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-data-catalog-encryption-${terraform_data.region.output}"
  description              = "Lets the Glue Data Catalog use its KMS key, so that users of the catalog need no rights on it."
  tags                     = var.tags
  trusted_services         = ["glue.amazonaws.com"]
  managed_policy_arns      = var.encryption_role.managed_policy_arns
  permissions_boundary_arn = var.encryption_role.permissions_boundary_arn

  inline_policies = {
    use-key = { statements = local.key_statements }
  }
}

resource "aws_glue_data_catalog_encryption_settings" "this" {
  data_catalog_encryption_settings {
    encryption_at_rest {
      catalog_encryption_mode         = local.encryption_mode
      sse_aws_kms_key_id              = var.encryption == "customer_key" ? data.aws_kms_key.this["catalog"].arn : null
      catalog_encryption_service_role = local.encryption_role_arn
    }

    connection_password_encryption {
      aws_kms_key_id                       = local.password_key_arn
      return_connection_password_encrypted = local.encrypts_passwords
    }
  }

  depends_on = [module.encryption_role, data.aws_kms_key.this]
}
