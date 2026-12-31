data "aws_caller_identity" "current" {}

data "aws_region" "current" {
  lifecycle {
    postcondition {
      condition     = var.scope == "regional" || self.region == "us-east-1"
      error_message = "scope cloudfront needs a provider in us-east-1. The provider is in ${self.region}."
    }
  }
}

data "aws_kms_key" "this" {
  count = var.logs.create && var.logs.destination == null && var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled && self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn must be an enabled customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT. Got ${self.key_spec} and ${self.key_usage}."
    }
  }
}
