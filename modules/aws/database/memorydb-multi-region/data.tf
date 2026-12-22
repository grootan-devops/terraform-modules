data "aws_partition" "primary" {
  provider = aws.primary
}

data "aws_region" "primary" {
  provider = aws.primary
}

data "aws_region" "replica" {
  provider = aws.replica
}

data "aws_caller_identity" "primary" {
  provider = aws.primary
}

data "aws_caller_identity" "replica" {
  provider = aws.replica
}

# Primary-Region key, checked in the primary Region (standard 3.3).
data "aws_kms_key" "primary" {
  provider = aws.primary
  key_id   = var.kms_key_arn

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
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.primary.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.primary.partition && split(":", self.arn)[3] == data.aws_region.primary.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.primary.partition} and Region ${data.aws_region.primary.region}, the primary Region."
    }
  }
}

# Replica-Region key, checked in the replica Region (standard 3.3).
data "aws_kms_key" "replica" {
  provider = aws.replica
  key_id   = var.replica_kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.replica.account_id
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name a key in the caller's account."
    }
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.primary.partition && split(":", self.arn)[3] == data.aws_region.replica.region
      error_message = "replica_kms_key_arn ${var.replica_kms_key_arn} must name a key in Region ${data.aws_region.replica.region}, the replica Region."
    }
  }
}
