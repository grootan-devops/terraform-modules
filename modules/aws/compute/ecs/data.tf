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
      condition     = try(split(":", self.arn)[3] == data.aws_region.current.region, false) && self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region} and in the account ${data.aws_caller_identity.current.account_id}, where the cluster is."
    }
  }
}

data "aws_subnet" "service" {
  for_each = length(var.services) == 0 ? {} : local.shared_subnets

  id = each.value
}

data "aws_subnet" "servers" {
  for_each = local.server_subnet_ids

  id = each.value
}
