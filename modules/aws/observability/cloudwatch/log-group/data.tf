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
    # The logs service principal must be in the Region where the key is stored.
    postcondition {
      condition     = split(":", self.arn)[1] == data.aws_partition.current.partition && split(":", self.arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} must name a key in partition ${data.aws_partition.current.partition} and Region ${data.aws_region.current.region}, where the log group is created."
    }
  }
}

data "aws_cloudwatch_log_data_protection_policy_document" "this" {
  count = var.data_protection.create ? 1 : 0

  name        = local.rendered_name
  description = var.data_protection.description

  statement {
    sid              = "Audit"
    data_identifiers = var.data_protection.data_identifiers

    operation {
      audit {
        findings_destination {
          dynamic "cloudwatch_logs" {
            for_each = var.data_protection.audit_destinations.cloudwatch_logs_log_group == null ? [] : [var.data_protection.audit_destinations.cloudwatch_logs_log_group]

            content {
              log_group = cloudwatch_logs.value
            }
          }

          dynamic "firehose" {
            for_each = var.data_protection.audit_destinations.firehose_delivery_stream == null ? [] : [var.data_protection.audit_destinations.firehose_delivery_stream]

            content {
              delivery_stream = firehose.value
            }
          }

          dynamic "s3" {
            for_each = var.data_protection.audit_destinations.s3_bucket == null ? [] : [var.data_protection.audit_destinations.s3_bucket]

            content {
              bucket = s3.value
            }
          }
        }
      }
    }
  }

  statement {
    sid              = "Deidentify"
    data_identifiers = var.data_protection.data_identifiers

    operation {
      deidentify {
        mask_config {}
      }
    }
  }

  dynamic "configuration" {
    for_each = length(var.data_protection.custom_data_identifiers) > 0 ? [var.data_protection.custom_data_identifiers] : []

    content {
      dynamic "custom_data_identifier" {
        for_each = configuration.value

        content {
          name  = custom_data_identifier.key
          regex = custom_data_identifier.value
        }
      }
    }
  }
}
