data "aws_caller_identity" "current" {}

# The checked key is the per-table key when encryption.kms_key_arn is set, otherwise the table
# bucket's key that the table inherits.
data "aws_kms_key" "this" {
  key_id = local.table_kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "The table key ${local.table_kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "The table key ${local.table_kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "The table key ${local.table_kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "The table key ${local.table_kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "The table key ${local.table_kms_key_arn} must name a key in the caller's account."
    }
    # Field 3 of a key ARN is its Region. A table uses a key in its own Region.
    postcondition {
      condition     = split(":", local.table_kms_key_arn)[3] == data.aws_region.current.region
      error_message = "The table key ${local.table_kms_key_arn} is in Region ${split(":", local.table_kms_key_arn)[3]}, but the table is created in ${data.aws_region.current.region}. Allowed: a key in the table's Region."
    }
  }
}

data "aws_region" "current" {
  lifecycle {
    # Field 3 of a table bucket ARN is its Region, field 4 its account.
    postcondition {
      condition     = split(":", var.table_bucket_arn)[3] == self.region && split(":", var.table_bucket_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "table_bucket_arn ${var.table_bucket_arn} is in Region ${split(":", var.table_bucket_arn)[3]} and account ${split(":", var.table_bucket_arn)[4]}, but the table is created in ${self.region} and account ${data.aws_caller_identity.current.account_id}. Allowed: a table bucket in the caller's account and Region."
    }
  }
}
