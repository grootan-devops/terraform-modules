data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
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
    # DynamoDB calls DescribeKey in the table's Region, so the key must be in the provider's Region
    # and partition.
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the table is created."
    }
  }
}

# The same inline key check for each replica key. KMS answers DescribeKey only in the key's own
# Region, so each read is sent to the replica's Region; variables.tf has already checked that the
# key ARN names that Region. The preconditions run before the read.
data "aws_kms_key" "replica" {
  for_each = var.replicas

  region = each.key
  key_id = each.value.kms_key_arn

  lifecycle {
    # L7
    precondition {
      condition     = each.key != data.aws_region.current.region
      error_message = "replicas contains ${each.key}, the Region the table is created in. Allowed: replica Regions other than ${data.aws_region.current.region}."
    }
    # L8
    precondition {
      condition     = split(":", each.value.kms_key_arn)[1] == data.aws_partition.current.partition
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} is not in partition ${data.aws_partition.current.partition}. Allowed: a key in the table's partition."
    }
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["SYMMETRIC_DEFAULT"], self.key_spec)
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "replicas[\"${each.key}\"].kms_key_arn ${each.value.kms_key_arn} must name a key in the caller's account."
    }
  }
}
