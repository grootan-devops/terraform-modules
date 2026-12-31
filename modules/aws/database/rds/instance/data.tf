data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  for_each = merge(
    var.encryption == "customer_key" ? { database = { arn = var.kms_key_arn, region = null } } : {},
    var.backup_copy == null ? {} : { copy = { arn = var.backup_copy.kms_key_arn, region = var.backup_copy.region } },
  )

  key_id = each.value.arn
  region = each.value.region

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled
      error_message = "The KMS key of the ${each.key} must be an enabled key."
    }

    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "The KMS key of the ${each.key} must be a customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "The KMS key of the ${each.key} must have the spec SYMMETRIC_DEFAULT."
    }

    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "The KMS key of the ${each.key} must have the usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id
      error_message = "The KMS key of the ${each.key} must be in the caller's account."
    }

    postcondition {
      condition     = each.key != "database" || split(":", each.value.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn must be a key in ${data.aws_region.current.region}, where the database is."
    }
  }
}

ephemeral "aws_secretsmanager_secret_version" "master" {
  count = var.master_user == null ? 0 : 1

  secret_id  = var.master_user.secret_arn
  version_id = var.master_user.secret_version_id

  lifecycle {
    precondition {
      condition     = split(":", var.master_user.secret_arn)[3] == data.aws_region.current.region
      error_message = "master_user.secret_arn must be a secret in ${data.aws_region.current.region}, where the database is. Got ${var.master_user.secret_arn}."
    }

    postcondition {
      condition     = can(regex(local.password_pattern, can(keys(jsondecode(self.secret_string))) ? jsondecode(self.secret_string).password : self.secret_string))
      error_message = "The secret of master_user must have the password alone, or JSON with the key password. AWS wants 8 to ${local.password_length} characters of printable ASCII for ${var.engine}, without ${local.password_refused}."
    }
  }
}

ephemeral "aws_secretsmanager_secret_version" "tenant" {
  for_each = local.tenant_databases

  secret_id  = each.value.master_user.secret_arn
  version_id = each.value.master_user.secret_version_id

  lifecycle {
    precondition {
      condition     = split(":", each.value.master_user.secret_arn)[3] == data.aws_region.current.region
      error_message = "oracle.tenant_databases[\"${each.key}\"].master_user.secret_arn must be a secret in ${data.aws_region.current.region}, where the database is. Got ${each.value.master_user.secret_arn}."
    }

    postcondition {
      condition     = can(regex(local.password_pattern, can(keys(jsondecode(self.secret_string))) ? jsondecode(self.secret_string).password : self.secret_string))
      error_message = "The secret of oracle.tenant_databases[\"${each.key}\"].master_user must have the password alone, or JSON with the key password. AWS wants 8 to ${local.password_length} characters of printable ASCII for ${var.engine}, without ${local.password_refused}."
    }
  }
}
