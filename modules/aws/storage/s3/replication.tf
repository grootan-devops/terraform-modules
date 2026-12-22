resource "aws_s3_bucket_replication_configuration" "this" {
  for_each = var.replication.create ? toset(["this"]) : toset([])

  bucket = aws_s3_bucket.this.id
  role   = module.replication_role["replication"].arn

  dynamic "rule" {
    for_each = local.replication_rules

    content {
      id       = rule.key
      priority = rule.value.priority
      status   = rule.value.enabled ? "Enabled" : "Disabled"

      # Always a V2 rule with a filter; an empty filter replicates every object.
      filter {
        prefix = length(rule.value.filter.tags) == 0 ? rule.value.filter.prefix : null

        dynamic "tag" {
          for_each = length(rule.value.filter.tags) == 1 && rule.value.filter.prefix == null ? rule.value.filter.tags : {}

          content {
            key   = tag.key
            value = tag.value
          }
        }

        dynamic "and" {
          for_each = length(rule.value.filter.tags) > 1 || (length(rule.value.filter.tags) == 1 && rule.value.filter.prefix != null) ? [rule.value.filter] : []

          content {
            prefix = and.value.prefix
            tags   = and.value.tags
          }
        }
      }

      delete_marker_replication {
        status = rule.value.delete_marker_replication ? "Enabled" : "Disabled"
      }

      # Every object in this bucket is SSE-KMS, so SSE-KMS objects are always selected and the
      # replica key is always set.
      source_selection_criteria {
        sse_kms_encrypted_objects {
          status = "Enabled"
        }
      }

      destination {
        bucket        = rule.value.destination_bucket_arn
        storage_class = rule.value.storage_class
        account       = rule.value.destination_account_id

        encryption_configuration {
          replica_kms_key_id = rule.value.replica_kms_key_arn
        }

        dynamic "access_control_translation" {
          for_each = rule.value.destination_account_id == null ? [] : ["Destination"]

          content {
            owner = access_control_translation.value
          }
        }

        dynamic "metrics" {
          for_each = rule.value.metrics_enabled ? ["Enabled"] : []

          content {
            status = metrics.value

            dynamic "event_threshold" {
              for_each = rule.value.replication_time_enabled ? [15] : []

              content {
                minutes = event_threshold.value
              }
            }
          }
        }

        dynamic "replication_time" {
          for_each = rule.value.replication_time_enabled ? ["Enabled"] : []

          content {
            status = replication_time.value

            time {
              minutes = 15
            }
          }
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = alltrue([for rule in values(local.replication_rules) : rule.destination_bucket_arn != local.bucket_arn])
      error_message = "replication.rules ${jsonencode([for key, rule in local.replication_rules : key if rule.destination_bucket_arn == local.bucket_arn])} name this bucket (${local.bucket_arn}) as the destination. Allowed: a different bucket."
    }
  }

  depends_on = [
    aws_s3_bucket_versioning.this,
    aws_s3_bucket_logging.this,
  ]
}
