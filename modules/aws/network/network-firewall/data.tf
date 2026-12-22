data "aws_caller_identity" "current" {}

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
  }
}

# Reads each mapped subnet so a subnet outside firewall.vpc_id, or a DUALSTACK mapping on an
# IPv4-only subnet, fails at plan time instead of at apply.
data "aws_subnet" "this" {
  for_each = var.firewall.subnet_mappings

  id = each.value.subnet_id

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.firewall.vpc_id
      error_message = "firewall.subnet_mappings[\"${each.key}\"] subnet ${each.value.subnet_id} is in ${self.vpc_id}, not in firewall.vpc_id ${var.firewall.vpc_id}."
    }
    postcondition {
      condition     = each.value.ip_address_type != "DUALSTACK" || try(length(self.ipv6_cidr_block) > 0, false)
      error_message = "firewall.subnet_mappings[\"${each.key}\"] asks for DUALSTACK but subnet ${each.value.subnet_id} has no IPv6 CIDR block."
    }
  }
}
