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
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the node group is created."
    }
  }
}

data "aws_subnet" "this" {
  for_each = toset(var.network.subnet_ids)

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.available_ip_address_count >= 6
      error_message = "Subnet ${each.value} has ${self.available_ip_address_count} free IP addresses; nodes need addresses for their network interfaces and pods."
    }
  }
}
