data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = local.creates_log_group && var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn must be an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn must be a customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT. Got ${self.key_spec} and ${self.key_usage}."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn must be in the caller's account."
    }

    postcondition {
      condition     = split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, where the log group is."
    }
  }
}
