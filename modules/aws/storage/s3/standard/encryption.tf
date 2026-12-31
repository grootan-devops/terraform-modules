resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  bucket = aws_s3_bucket.this.id

  rule {
    blocked_encryption_types = ["SSE-C"]
    bucket_key_enabled       = var.encryption == "customer_key"

    apply_server_side_encryption_by_default {
      sse_algorithm     = var.encryption == "customer_key" ? "aws:kms" : "AES256"
      kms_master_key_id = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : null
    }
  }

  depends_on = [aws_s3_bucket_versioning.this]
}
