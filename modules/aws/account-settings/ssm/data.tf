data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = local.key_in_use ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn ${var.kms_key_arn} must be an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must be a customer managed key. For the key of AWS, set encryption = \"aws_key\"."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must be a symmetric key for encryption (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT)."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must be a key of account ${data.aws_caller_identity.current.account_id}."
    }

    postcondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must be a key in Region ${data.aws_region.current.region}, where the logs are."
    }
  }
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
