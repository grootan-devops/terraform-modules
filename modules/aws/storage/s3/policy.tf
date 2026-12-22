resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  policy = local.bucket_policy

  lifecycle {
    precondition {
      condition     = length(local.bucket_policy) <= 20480
      error_message = "The rendered bucket policy is ${length(local.bucket_policy)} bytes. Allowed: at most 20480 bytes (20 KB) per S3 bucket policy. Reduce policy_statements."
    }
  }

  depends_on = [aws_s3_bucket_server_side_encryption_configuration.this]
}
