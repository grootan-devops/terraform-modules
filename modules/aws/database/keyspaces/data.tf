data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {
  lifecycle {
    postcondition {
      condition     = !contains(var.replica_regions, self.region)
      error_message = "replica_regions must not have ${self.region}: the keyspace itself is already there."
    }
  }
}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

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
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "kms_key_arn must be a key with the spec SYMMETRIC_DEFAULT."
    }

    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must be a key with the usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn must be a key in the caller's account."
    }

    postcondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, where the tables are."
    }
  }
}
