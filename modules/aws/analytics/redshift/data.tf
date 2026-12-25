data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_kms_key" "this" {
  count = var.encryption == "customer_key" ? 1 : 0

  key_id = var.kms_key_arn

  lifecycle {
    postcondition {
      condition     = self.key_state == "Enabled" && self.enabled && self.key_manager == "CUSTOMER"
      error_message = "kms_key_arn ${var.kms_key_arn} must be an enabled customer managed key."
    }

    postcondition {
      condition     = self.key_spec == "SYMMETRIC_DEFAULT" && self.key_usage == "ENCRYPT_DECRYPT"
      error_message = "kms_key_arn ${var.kms_key_arn} must have the spec SYMMETRIC_DEFAULT and the usage ENCRYPT_DECRYPT."
    }

    postcondition {
      condition     = self.aws_account_id == data.aws_caller_identity.current.account_id && try(split(":", self.arn)[3], "") == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must be a key of this account in ${data.aws_region.current.region}, where the warehouse is."
    }
  }
}

data "aws_subnet" "this" {
  count = length(var.subnet_ids)

  id = var.subnet_ids[count.index]
}

ephemeral "aws_secretsmanager_secret_version" "master" {
  count = var.master_user == null ? 0 : 1

  secret_id  = var.master_user.secret_arn
  version_id = var.master_user.secret_version_id

  lifecycle {
    postcondition {
      condition     = alltrue([for pattern in ["^[!#-&(-.0-?A-Z\\[\\]-~]{8,64}$", "[a-z]", "[A-Z]", "[0-9]"] : can(regex(pattern, try(jsondecode(self.secret_string).password, self.secret_string)))])
      error_message = "The secret ${var.master_user.secret_arn} must hold JSON with the key password, or only the password. AWS wants 8 to 64 printable characters with an uppercase letter, a lowercase letter and a digit, without spaces, quotes, /, \\ and @."
    }
  }
}
