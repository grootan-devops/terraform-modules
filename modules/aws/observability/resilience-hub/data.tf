data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" && length(var.policies) + length(var.systems) + length(var.services) + length([for test in values(var.failure_tests) : test if var.failure_test_logs.create || try(test.schedule != null, false)]) > 0 ? 1 : 0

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
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}."
    }
  }
}

resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}
