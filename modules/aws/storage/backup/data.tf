data "aws_caller_identity" "current" {}

data "aws_partition" "current" {
  lifecycle {
    postcondition {
      condition     = var.role.arn == null ? true : split(":", var.role.arn)[1] == self.partition
      error_message = "role.arn ${coalesce(var.role.arn, "null")} is not in the caller's partition ${self.partition}."
    }
  }
}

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
  }
}

data "aws_backup_vault" "existing" {
  for_each = var.vault.create ? toset([]) : toset(["this"])

  name = local.existing_vault_name

  lifecycle {
    precondition {
      condition     = split(":", var.vault.arn)[1] == data.aws_partition.current.partition && split(":", var.vault.arn)[3] == data.aws_region.current.region && split(":", var.vault.arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "vault.arn ${var.vault.arn} must name a vault in the caller's partition (${data.aws_partition.current.partition}), Region (${data.aws_region.current.region}) and account (${data.aws_caller_identity.current.account_id})."
    }
    postcondition {
      condition     = self.kms_key_arn == data.aws_kms_key.this.arn
      error_message = "The existing vault ${var.vault.arn} is encrypted with ${self.kms_key_arn}, not with kms_key_arn (${data.aws_kms_key.this.arn}). Allowed: an existing vault that already uses kms_key_arn; a vault's key cannot be changed."
    }
  }
}
