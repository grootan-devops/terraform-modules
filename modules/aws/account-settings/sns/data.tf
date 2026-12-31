data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.delivery_logs.create && var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "kms_key_arn must be an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn must be a customer managed key. For the key of AWS, set encryption = \"aws_key\"."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "kms_key_arn must have the spec SYMMETRIC_DEFAULT."
    }

    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must have the usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn must be a key in the caller's account."
    }

    postcondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, where the logs are."
    }
  }
}

resource "terraform_data" "location" {
  input = {
    account_id = data.aws_caller_identity.current.account_id
    region     = data.aws_region.current.region
  }

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output.region == data.aws_region.current.region && self.output.account_id == data.aws_caller_identity.current.account_id
      error_message = "This call was made in ${self.output.region} of account ${self.output.account_id}, and the provider now works in ${data.aws_region.current.region} of ${data.aws_caller_identity.current.account_id}. AWS writes the logs to a group with the Region and account in its name. Use the old provider, or make another module call."
    }
  }
}
