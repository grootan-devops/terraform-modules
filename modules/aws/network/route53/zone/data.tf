data "aws_caller_identity" "current" {}

# X9: query log groups, DNSSEC signing keys and Route 53 metrics exist only in us-east-1.
data "aws_region" "us_east_1" {
  provider = aws.us_east_1

  lifecycle {
    postcondition {
      condition     = self.region == "us-east-1"
      error_message = "The aws.us_east_1 provider passed to this module is configured for Region ${self.region}. Allowed: us-east-1. Pass providers = { aws.us_east_1 = <a provider with region = \"us-east-1\"> }."
    }
  }
}

data "aws_kms_key" "this" {
  provider = aws.us_east_1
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
    # X8: the query log group lives in us-east-1 and CloudWatch Logs needs the key in the group's Region.
    postcondition {
      condition     = try(split(":", self.arn)[3] == data.aws_region.us_east_1.region, false)
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in ${data.aws_region.us_east_1.region}, where the query log group is created."
    }
  }
}

data "aws_kms_key" "signing" {
  for_each = var.dnssec.key_signing_keys
  provider = aws.us_east_1
  key_id   = each.value.signing_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name an enabled key."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name a customer managed key."
    }
    postcondition {
      condition     = contains(["ECC_NIST_P256"], self.key_spec)
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name a key with spec ECC_NIST_P256 (Route 53 DNSSEC requirement). Got ${self.key_spec}."
    }
    postcondition {
      condition     = self.key_usage == "SIGN_VERIFY"
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name a key with usage SIGN_VERIFY. Got ${self.key_usage}."
    }
    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name a key in the caller's account."
    }
    # X8: Route 53 accepts DNSSEC signing keys in us-east-1 only.
    postcondition {
      condition     = try(split(":", self.arn)[3] == data.aws_region.us_east_1.region, false)
      error_message = "dnssec.key_signing_keys[\"${each.key}\"].signing_key_arn ${each.value.signing_key_arn} must name a key in ${data.aws_region.us_east_1.region}."
    }
  }
}

# X10: a private zone resolves only in VPCs with DNS support and DNS hostnames on. The VPCs are read
# with the default provider, in the Region the zone associates them in.
data "aws_vpc" "this" {
  for_each = var.zone.vpc_ids
  id       = each.value

  lifecycle {
    postcondition {
      condition     = self.enable_dns_support && self.enable_dns_hostnames
      error_message = "zone.vpc_ids[\"${each.key}\"] ${each.value} must have enable_dns_support and enable_dns_hostnames on. Got enable_dns_support = ${self.enable_dns_support}, enable_dns_hostnames = ${self.enable_dns_hostnames}."
    }
  }
}
