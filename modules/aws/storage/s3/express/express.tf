resource "aws_s3_directory_bucket" "this" {
  bucket          = local.bucket_name
  data_redundancy = var.local_zone ? "SingleLocalZone" : "SingleAvailabilityZone"
  force_destroy   = var.force_destroy
  tags            = local.tags

  location {
    name = var.zone_id
    type = var.local_zone ? "LocalZone" : "AvailabilityZone"
  }

  lifecycle {
    ignore_changes = [bucket, data_redundancy, location]

    postcondition {
      condition     = self.bucket == local.bucket_name && self.location[0].type == (var.local_zone ? "LocalZone" : "AvailabilityZone")
      error_message = "This call has the bucket ${self.bucket}, and the inputs now ask for ${local.bucket_name}${var.local_zone ? " in a Local Zone" : ""}. A new name or zone would delete the bucket with its files. Take the old inputs back, or make another module call and copy the files."
    }
  }
}

resource "terraform_data" "kms_key" {
  count = var.encryption == "customer_key" ? 1 : 0

  input = var.kms_key_arn

  lifecycle {
    ignore_changes = [input]

    postcondition {
      condition     = self.output == var.kms_key_arn
      error_message = "The bucket uses the key ${self.output}. AWS allows only one key in the whole life of a directory bucket. Take the old key back, or make another module call and copy the files."
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_directory_bucket.this.bucket

  rule {
    bucket_key_enabled = true

    apply_server_side_encryption_by_default {
      sse_algorithm     = var.encryption == "customer_key" ? "aws:kms" : "AES256"
      kms_master_key_id = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
    }
  }

  depends_on = [terraform_data.kms_key]
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_directory_bucket.this.bucket
  policy = local.bucket_policy
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  count = local.cleans_up ? 1 : 0

  bucket = aws_s3_directory_bucket.this.bucket

  dynamic "rule" {
    for_each = var.retention.delete_after_days != null || var.retention.abort_uploads_after_days > 0 ? [var.retention] : []

    content {
      id     = "retention"
      status = "Enabled"

      filter {}

      dynamic "expiration" {
        for_each = rule.value.delete_after_days == null ? [] : [rule.value.delete_after_days]

        content {
          days = expiration.value
        }
      }

      dynamic "abort_incomplete_multipart_upload" {
        for_each = rule.value.abort_uploads_after_days > 0 ? [rule.value.abort_uploads_after_days] : []

        content {
          days_after_initiation = abort_incomplete_multipart_upload.value
        }
      }
    }
  }

  dynamic "rule" {
    for_each = var.lifecycle_rules

    content {
      id     = rule.key
      status = rule.value.enabled ? "Enabled" : "Disabled"

      filter {
        prefix                   = local.lifecycle_filters[rule.key].simple ? rule.value.prefix : null
        object_size_greater_than = local.lifecycle_filters[rule.key].simple ? rule.value.larger_than_bytes : null
        object_size_less_than    = local.lifecycle_filters[rule.key].simple ? rule.value.smaller_than_bytes : null

        dynamic "and" {
          for_each = local.lifecycle_filters[rule.key].simple ? [] : [rule.value]

          content {
            prefix                   = and.value.prefix
            object_size_greater_than = and.value.larger_than_bytes
            object_size_less_than    = and.value.smaller_than_bytes
          }
        }
      }

      expiration {
        days = rule.value.delete_after_days
      }
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}
