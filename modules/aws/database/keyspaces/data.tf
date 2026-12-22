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
  }
}

# Identity policies for the caller to attach to its own roles; Keyspaces has no resource-based
# policy. AWS requires Select on the system keyspaces (system*) for every CQL driver connection.
data "aws_iam_policy_document" "reader" {
  for_each = length(var.tables) > 0 ? toset(["this"]) : toset([])

  statement {
    sid       = "KeyspacesSelect"
    effect    = "Allow"
    actions   = ["cassandra:Select"]
    resources = concat([for key in sort(keys(var.tables)) : aws_keyspaces_table.this[key].arn], [local.system_keyspaces_arn])
  }

  statement {
    sid       = "KmsDecrypt"
    effect    = "Allow"
    actions   = ["kms:Decrypt", "kms:DescribeKey"]
    resources = [data.aws_kms_key.this.arn]

    condition {
      test     = "StringLike"
      variable = "kms:ViaService"
      values   = [local.kms_via_service]
    }
  }
}

data "aws_iam_policy_document" "writer" {
  for_each = length(var.tables) > 0 ? toset(["this"]) : toset([])

  statement {
    sid       = "KeyspacesSelect"
    effect    = "Allow"
    actions   = ["cassandra:Select"]
    resources = concat([for key in sort(keys(var.tables)) : aws_keyspaces_table.this[key].arn], [local.system_keyspaces_arn])
  }

  statement {
    sid       = "KeyspacesModify"
    effect    = "Allow"
    actions   = ["cassandra:Modify"]
    resources = [for key in sort(keys(var.tables)) : aws_keyspaces_table.this[key].arn]
  }

  statement {
    sid    = "KmsEncryptDecrypt"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:Encrypt",
      "kms:GenerateDataKey",
      "kms:GenerateDataKeyWithoutPlaintext",
      "kms:ReEncryptFrom",
      "kms:ReEncryptTo",
    ]
    resources = [data.aws_kms_key.this.arn]

    condition {
      test     = "StringLike"
      variable = "kms:ViaService"
      values   = [local.kms_via_service]
    }
  }
}
