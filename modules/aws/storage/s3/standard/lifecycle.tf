resource "aws_s3_bucket_lifecycle_configuration" "this" {
  count = length(local.lifecycle_rules) > 0 ? 1 : 0

  bucket = aws_s3_bucket.this.id

  dynamic "rule" {
    for_each = local.lifecycle_rules

    content {
      id     = rule.value.id
      status = rule.value.enabled ? "Enabled" : "Disabled"

      filter {
        prefix                   = rule.value.filters == 1 ? rule.value.prefix : null
        object_size_greater_than = rule.value.filters == 1 ? rule.value.larger_than_bytes : null
        object_size_less_than    = rule.value.filters == 1 ? rule.value.smaller_than_bytes : null

        dynamic "tag" {
          for_each = rule.value.filters == 1 ? rule.value.tags : {}

          content {
            key   = tag.key
            value = tag.value
          }
        }

        dynamic "and" {
          for_each = rule.value.filters > 1 ? [rule.value] : []

          content {
            prefix                   = and.value.prefix
            object_size_greater_than = and.value.larger_than_bytes
            object_size_less_than    = and.value.smaller_than_bytes
            tags                     = length(and.value.tags) > 0 ? and.value.tags : null
          }
        }
      }

      dynamic "expiration" {
        for_each = rule.value.delete_after_days != null || rule.value.clean_delete_markers ? [rule.value] : []

        content {
          days                         = expiration.value.delete_after_days
          expired_object_delete_marker = expiration.value.delete_after_days == null ? true : null
        }
      }

      dynamic "noncurrent_version_expiration" {
        for_each = rule.value.delete_old_versions_after_days == null ? [] : [rule.value]

        content {
          noncurrent_days           = noncurrent_version_expiration.value.delete_old_versions_after_days
          newer_noncurrent_versions = noncurrent_version_expiration.value.keep_old_versions
        }
      }

      dynamic "abort_incomplete_multipart_upload" {
        for_each = rule.value.abort_uploads_after_days == null ? [] : [rule.value.abort_uploads_after_days]

        content {
          days_after_initiation = abort_incomplete_multipart_upload.value
        }
      }

      dynamic "transition" {
        for_each = rule.value.move_after_days

        content {
          storage_class = transition.key
          days          = transition.value
        }
      }

      dynamic "noncurrent_version_transition" {
        for_each = rule.value.move_old_versions_after_days

        content {
          storage_class   = noncurrent_version_transition.key
          noncurrent_days = noncurrent_version_transition.value
        }
      }
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}

resource "aws_s3_bucket_intelligent_tiering_configuration" "this" {
  for_each = var.archive_tiers

  bucket = aws_s3_bucket.this.id
  name   = each.key
  status = each.value.enabled ? "Enabled" : "Disabled"

  dynamic "filter" {
    for_each = each.value.prefix != null || length(each.value.tags) > 0 ? [each.value] : []

    content {
      prefix = filter.value.prefix
      tags   = length(filter.value.tags) > 0 ? filter.value.tags : null
    }
  }

  dynamic "tiering" {
    for_each = { for tier, days in { ARCHIVE_ACCESS = each.value.archive_after_days, DEEP_ARCHIVE_ACCESS = each.value.deep_archive_after_days } : tier => days if days != null }

    content {
      access_tier = tiering.key
      days        = tiering.value
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}
