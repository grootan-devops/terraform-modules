data "aws_caller_identity" "current" {}

data "aws_region" "primary" {}

data "aws_region" "replica" {
  provider = aws.replica
}

# Inline key check (standard 03 section 3.3), plus the multi-Region flag. A key that is not a
# multi-Region primary cannot be replicated.
data "aws_kms_key" "primary" {
  key_id = var.primary_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "primary_key_arn ${var.primary_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "primary_key_arn ${var.primary_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "primary_key_arn ${var.primary_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "primary_key_arn ${var.primary_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "primary_key_arn ${var.primary_key_arn} must name a key in the caller's account."
    }
    postcondition {
      condition     = self.multi_region == true
      error_message = "primary_key_arn ${var.primary_key_arn} must name a multi-Region primary key (multi_region = true)."
    }
  }
}
