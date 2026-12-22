data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_kms_key" "this" {
  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
    # Field 3 of a key ARN is its Region. The source key is in the source bucket's Region.
    postcondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} is in Region ${split(":", var.kms_key_arn)[3]}, but the source table bucket is in ${data.aws_region.current.region}. Allowed: the source bucket's key, in the source bucket's Region."
    }
  }
}

data "aws_region" "current" {
  lifecycle {
    # Field 3 of a table bucket ARN is its Region, field 4 its account.
    postcondition {
      condition     = split(":", var.source_table_bucket_arn)[3] == self.region && split(":", var.source_table_bucket_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "source_table_bucket_arn ${var.source_table_bucket_arn} is in Region ${split(":", var.source_table_bucket_arn)[3]} and account ${split(":", var.source_table_bucket_arn)[4]}, but the replication configuration is created in ${self.region} and account ${data.aws_caller_identity.current.account_id}. Allowed: a source table bucket in the caller's account and Region."
    }
  }
}
