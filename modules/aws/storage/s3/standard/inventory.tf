resource "aws_s3_bucket_inventory" "this" {
  for_each = var.inventories

  bucket                   = aws_s3_bucket.this.id
  name                     = each.key
  enabled                  = each.value.enabled
  included_object_versions = each.value.old_versions ? "All" : "Current"
  optional_fields          = each.value.fields

  schedule {
    frequency = each.value.frequency
  }

  dynamic "filter" {
    for_each = each.value.prefix == null ? [] : [each.value.prefix]

    content {
      prefix = filter.value
    }
  }

  destination {
    bucket {
      bucket_arn = each.value.bucket.arn
      account_id = coalesce(each.value.bucket.account_id, local.account_id)
      prefix     = each.value.bucket.prefix
      format     = each.value.format

      encryption {
        dynamic "sse_kms" {
          for_each = each.value.bucket.kms_key == null ? [] : [each.value.bucket.kms_key]

          content {
            key_id = sse_kms.value.arn
          }
        }

        dynamic "sse_s3" {
          for_each = each.value.bucket.kms_key == null ? ["on"] : []

          content {}
        }
      }
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}
