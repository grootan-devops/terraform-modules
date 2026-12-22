resource "aws_securitylake_data_lake" "this" {
  meta_store_manager_role_arn = var.meta_store_manager_role_arn
  tags                        = local.tags

  configuration {
    region = data.aws_region.current.region

    encryption_configuration = [{
      kms_key_id = data.aws_kms_key.this.arn
    }]

    dynamic "lifecycle_configuration" {
      for_each = var.expiration_days == null ? [] : [var.expiration_days]

      content {
        expiration {
          days = lifecycle_configuration.value
        }
      }
    }
  }
}
