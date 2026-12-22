resource "aws_s3_bucket_lifecycle_configuration" "this" {
  for_each = var.lifecycle_configuration.create ? toset(["this"]) : toset([])

  bucket = aws_s3_bucket.this.id

  dynamic "rule" {
    for_each = local.lifecycle_rules

    content {
      id     = rule.key
      status = rule.value.enabled ? "Enabled" : "Disabled"

      # An empty filter applies the rule to every object. More than one predicate needs "and";
      # a single tag uses "tag"; otherwise prefix and size sit directly in the filter.
      filter {
        prefix                   = length(rule.value.filter.tags) == 0 && rule.value.filter.object_size_greater_than == null && rule.value.filter.object_size_less_than == null ? rule.value.filter.prefix : null
        object_size_greater_than = length(rule.value.filter.tags) == 0 && rule.value.filter.prefix == null && rule.value.filter.object_size_less_than == null ? rule.value.filter.object_size_greater_than : null
        object_size_less_than    = length(rule.value.filter.tags) == 0 && rule.value.filter.prefix == null && rule.value.filter.object_size_greater_than == null ? rule.value.filter.object_size_less_than : null

        dynamic "tag" {
          for_each = length(rule.value.filter.tags) == 1 && rule.value.filter.prefix == null && rule.value.filter.object_size_greater_than == null && rule.value.filter.object_size_less_than == null ? rule.value.filter.tags : {}

          content {
            key   = tag.key
            value = tag.value
          }
        }

        dynamic "and" {
          for_each = length(rule.value.filter.tags) + length([for predicate in [rule.value.filter.prefix, rule.value.filter.object_size_greater_than, rule.value.filter.object_size_less_than] : predicate if predicate != null]) > 1 ? [rule.value.filter] : []

          content {
            prefix                   = and.value.prefix
            tags                     = length(and.value.tags) > 0 ? and.value.tags : null
            object_size_greater_than = and.value.object_size_greater_than
            object_size_less_than    = and.value.object_size_less_than
          }
        }
      }

      dynamic "abort_incomplete_multipart_upload" {
        for_each = rule.value.abort_incomplete_multipart_upload_days == null ? [] : [rule.value.abort_incomplete_multipart_upload_days]

        content {
          days_after_initiation = abort_incomplete_multipart_upload.value
        }
      }

      dynamic "expiration" {
        for_each = rule.value.expiration == null ? [] : [rule.value.expiration]

        content {
          days                         = expiration.value.days
          date                         = expiration.value.date
          expired_object_delete_marker = expiration.value.expired_object_delete_marker
        }
      }

      dynamic "transition" {
        for_each = rule.value.transitions

        content {
          days          = transition.value.days
          date          = transition.value.date
          storage_class = transition.value.storage_class
        }
      }

      dynamic "noncurrent_version_expiration" {
        for_each = rule.value.noncurrent_version_expiration == null ? [] : [rule.value.noncurrent_version_expiration]

        content {
          noncurrent_days           = noncurrent_version_expiration.value.noncurrent_days
          newer_noncurrent_versions = noncurrent_version_expiration.value.newer_noncurrent_versions
        }
      }

      dynamic "noncurrent_version_transition" {
        for_each = rule.value.noncurrent_version_transitions

        content {
          noncurrent_days           = noncurrent_version_transition.value.noncurrent_days
          newer_noncurrent_versions = noncurrent_version_transition.value.newer_noncurrent_versions
          storage_class             = noncurrent_version_transition.value.storage_class
        }
      }
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}
