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
    # The log group and durable execution state need the key in the function's Region; a
    # multi-Region primary or replica key in this Region passes.
    postcondition {
      condition     = try(split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the function and its log group are created."
    }
  }
}

# Index keys keep for_each valid when subnet IDs are unknown at plan.
data "aws_subnet" "network" {
  for_each = var.network == null ? {} : { for index, id in var.network.subnet_ids : tostring(index) => id }

  id = each.value

  lifecycle {
    postcondition {
      condition     = self.vpc_id == var.network.vpc_id
      error_message = "network.subnet_ids entry ${each.value} is in ${self.vpc_id}, not in network.vpc_id ${var.network.vpc_id}."
    }
    postcondition {
      condition     = !var.network.ipv6_allowed_for_dual_stack || (try(length(self.ipv6_cidr_block) > 0, false) && !self.ipv6_native)
      error_message = "network.ipv6_allowed_for_dual_stack is true but subnet ${each.value} is not dual-stack (IPv6 CIDR \"${coalesce(try(self.ipv6_cidr_block, ""), "none")}\", IPv6-only ${self.ipv6_native}). Allowed: subnets with both an IPv4 and an IPv6 CIDR block."
    }
  }
}
