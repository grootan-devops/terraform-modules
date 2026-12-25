data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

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

    postcondition {
      condition     = try(split(":", self.arn)[3] == data.aws_region.current.region, false)
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, the Region of the function."
    }
  }
}

data "aws_subnet" "this" {
  count = local.own_connector ? length(var.network.subnet_ids) : 0

  id = var.network.subnet_ids[count.index]
}
