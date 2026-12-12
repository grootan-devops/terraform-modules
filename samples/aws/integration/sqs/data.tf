###############################################################################
# Account context
###############################################################################

data "aws_caller_identity" "current" {
  count = var.create ? 1 : 0
}


data "aws_partition" "current" {
  count = var.create ? 1 : 0
}


data "aws_region" "current" {
  count = var.create ? 1 : 0
}


# kms.mode = "existing": check the key at plan time. The module never changes the
# existing key's policy; the caller grants the producers and consumers on it.
data "aws_kms_key" "existing" {
  count = local.lookup_existing_kms ? 1 : 0

  key_id = var.kms.key_arn

  lifecycle {
    postcondition {
      condition     = self.enabled
      error_message = "kms.key_arn (${var.kms.key_arn}) is not enabled. Enable the key or pass another one."
    }
    postcondition {
      condition     = self.key_manager == "CUSTOMER"
      error_message = "kms.key_arn must be a customer managed key. AWS managed keys (alias/aws/sqs) cannot grant cross-service or cross-account producers."
    }
    postcondition {
      condition     = self.key_usage == "ENCRYPT_DECRYPT" && self.key_spec == "SYMMETRIC_DEFAULT"
      error_message = "kms.key_arn must be a symmetric ENCRYPT_DECRYPT key. SQS server-side encryption supports only symmetric keys."
    }
  }
}
