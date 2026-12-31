data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn must name an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn must name a customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must name a symmetric key for encryption (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT)."
    }

    postcondition {
      condition     = !contains(["AWS_CLOUDHSM", "EXTERNAL", "EXTERNAL_KEY_STORE"], self.origin)
      error_message = "kms_key_arn must name a key with key material from AWS KMS. SES takes no imported or external key."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id && split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn must name a key of this account in ${data.aws_region.current.region}."
    }
  }
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
