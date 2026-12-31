data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  for_each = local.customer_keys

  key_id = each.value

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
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "The KMS key of ${each.key} must be in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the table bucket is."
    }
  }
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
