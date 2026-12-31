data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_subnet" "source" {
  for_each = merge([for label, source in var.health_check_sources : { for index, subnet_id in source.subnet_ids : "${label}/${index}" => subnet_id }]...)

  id = each.value
}

data "aws_region" "us_east_1" {
  provider = aws.us_east_1

  lifecycle {
    postcondition {
      condition     = self.region == "us-east-1"
      error_message = "The provider aws.us_east_1 is set to ${self.region}. It must be us-east-1: Route 53 keeps logs, signing keys and metrics only there."
    }
  }
}

data "aws_kms_key" "this" {
  provider = aws.us_east_1
  count    = var.query_logs.create && var.encryption == "customer_key" ? 1 : 0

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
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT. Got ${self.key_spec} and ${self.key_usage}."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn must be in the caller's account."
    }

    postcondition {
      condition     = split(":", self.arn)[3] == data.aws_region.us_east_1.region
      error_message = "kms_key_arn must be a key in us-east-1, where Route 53 writes the query logs."
    }
  }
}

data "aws_kms_key" "signing" {
  provider = aws.us_east_1
  for_each = var.dnssec.key_signing_keys

  key_id = each.value.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled && self.key_manager == "CUSTOMER"
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].kms_key_arn must be an enabled customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "ECC_NIST_P256" && self.key_usage == "SIGN_VERIFY"
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].kms_key_arn must have the spec ECC_NIST_P256 and the usage SIGN_VERIFY. Got ${self.key_spec} and ${self.key_usage}."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].kms_key_arn must be in the caller's account."
    }
  }
}
