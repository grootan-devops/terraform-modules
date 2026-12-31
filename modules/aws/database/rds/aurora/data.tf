data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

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
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key with spec SYMMETRIC_DEFAULT and usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in the caller's account."
    }

    postcondition {
      condition     = split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in ${data.aws_region.current.region}, where the cluster is."
    }
  }
}

data "aws_rds_clusters" "existing" {
  count = var.global == null ? 0 : 1
}

ephemeral "aws_secretsmanager_secret_version" "master" {
  count = var.master_user == null ? 0 : 1

  secret_id  = var.master_user.secret_arn
  version_id = var.master_user.secret_version_id

  lifecycle {
    postcondition {
      condition     = can(regex("^[!#-.0-?A-~]{8,41}$", try(jsondecode(self.secret_string).password, self.secret_string)))
      error_message = "The secret ${var.master_user.secret_arn} must hold JSON with the key password, or only the password. AWS takes 8 to 41 printable characters, without spaces, /, \" and @."
    }
  }
}
