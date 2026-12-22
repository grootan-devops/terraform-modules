data "aws_caller_identity" "current" {}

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
    # Field 3 of a key ARN is its Region. A table bucket uses a key in its own Region.
    postcondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} is in Region ${split(":", var.kms_key_arn)[3]}, but the table bucket is created in ${data.aws_region.current.region}. Allowed: a key in the table bucket's Region."
    }
  }
}

data "aws_region" "current" {}
