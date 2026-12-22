resource "aws_s3_bucket_logging" "this" {
  for_each = var.logging.create ? toset(["this"]) : toset([])

  bucket        = aws_s3_bucket.this.id
  target_bucket = var.logging.s3.target_bucket
  target_prefix = local.logging_target_prefix

  target_object_key_format {
    dynamic "partitioned_prefix" {
      for_each = var.logging.s3.key_format == "partitioned" ? [var.logging.s3.partition_date_source] : []

      content {
        partition_date_source = partitioned_prefix.value
      }
    }

    dynamic "simple_prefix" {
      for_each = var.logging.s3.key_format == "simple" ? [true] : []

      content {}
    }
  }

  lifecycle {
    precondition {
      condition     = var.logging.s3.target_bucket != local.bucket_name
      error_message = "logging.s3.target_bucket is ${var.logging.s3.target_bucket}, the bucket itself. Allowed: a separate SSE-S3 log bucket; this bucket uses SSE-KMS and logging into itself would log its own log writes."
    }
  }

  depends_on = [aws_s3_bucket_lifecycle_configuration.this]
}
