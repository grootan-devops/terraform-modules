data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_bedrock_foundation_model_agreement_offers" "this" {
  for_each = var.model_agreements

  model_id   = each.key
  offer_type = "PUBLIC"
}

data "aws_kms_key" "this" {
  count = local.needs_key ? 1 : 0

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
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with usage ENCRYPT_DECRYPT."
    }
    postcondition {
      condition     = self.aws_account_id == local.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }
    postcondition {
      condition     = split(":", self.arn)[1] == local.partition && split(":", self.arn)[3] == local.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${local.partition} and Region ${local.region}."
    }
  }
}

resource "terraform_data" "region" {
  input = local.region

  lifecycle {
    ignore_changes = [input]
  }
}
