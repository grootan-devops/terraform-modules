#trivy:ignore:AWS-0089
resource "aws_s3_bucket" "this" {
  bucket           = local.bucket_name
  bucket_namespace = var.bucket_namespace
  force_destroy    = var.force_destroy
  tags             = local.tags

  lifecycle {
    ignore_changes = [bucket, bucket_namespace]

    precondition {
      condition     = length(local.bucket_name) >= 3 && length(local.bucket_name) <= 63
      error_message = "The bucket name ${local.bucket_name} has ${length(local.bucket_name)} characters. S3 allows 3 to 63. Shorten application, name or bucket_name${local.name_suffix == "" ? "" : ": with ${local.name_suffix} at the end, ${63 - length(local.name_suffix)} characters are left for them"}."
    }

    precondition {
      condition     = var.bucket_namespace == "global" || !contains(["me-south-1", "me-central-1"], local.region)
      error_message = "The account regional namespace does not exist in ${local.region}. Set bucket_namespace = \"global\"."
    }
  }
}

resource "aws_s3_bucket_ownership_controls" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

#trivy:ignore:AWS-0090
resource "aws_s3_bucket_versioning" "this" {
  bucket = aws_s3_bucket.this.id

  versioning_configuration {
    status = var.versioning ? "Enabled" : "Suspended"
  }

  depends_on = [aws_s3_bucket_public_access_block.this]
}

resource "aws_s3_bucket_object_lock_configuration" "this" {
  count = var.object_lock != null ? 1 : 0

  bucket = aws_s3_bucket.this.id

  dynamic "rule" {
    for_each = var.object_lock.mode == null ? [] : [var.object_lock]

    content {
      default_retention {
        mode  = rule.value.mode
        days  = rule.value.days
        years = rule.value.years

        dynamic "default_event_hold" {
          for_each = rule.value.event_hold[*]

          content {
            days  = default_event_hold.value.days
            years = default_event_hold.value.years
          }
        }
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}
