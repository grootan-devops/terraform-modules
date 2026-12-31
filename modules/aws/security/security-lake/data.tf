data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  for_each = local.customer_keys

  key_id = each.value
  region = each.key

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "The KMS key of ${each.key} must be an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "The KMS key of ${each.key} must be a customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "The KMS key of ${each.key} must have the spec SYMMETRIC_DEFAULT."
    }

    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "The KMS key of ${each.key} must have the usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "The KMS key of ${each.key} must be in the caller's account."
    }

    postcondition {
      condition     = !self.multi_region
      error_message = "The KMS key of ${each.key} must not be a multi-Region key: Security Lake does not take one."
    }

    postcondition {
      condition     = split(":", each.value)[3] == each.key
      error_message = "The KMS key of ${each.key} must be a key of that Region. Got ${each.value}."
    }
  }
}
