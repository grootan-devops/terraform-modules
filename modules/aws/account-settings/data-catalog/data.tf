data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  for_each = local.checked_keys

  key_id = each.value

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled && self.key_manager == "CUSTOMER"
      error_message = "The key for the ${each.key} must be an enabled customer managed key. Got ${each.value}."
    }
    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "The key for the ${each.key} must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT. Got ${self.key_spec} and ${self.key_usage}."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "The key for the ${each.key} must be in the account and Region of the catalog, ${data.aws_caller_identity.current.account_id} and ${data.aws_region.current.region}. Got ${self.arn}."
    }
  }
}
