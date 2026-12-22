resource "aws_s3tables_table_bucket_policy" "this" {
  for_each = var.bucket_policy.create ? {
    this = local.bucket_policy
  } : {}

  table_bucket_arn = aws_s3tables_table_bucket.this.arn
  resource_policy  = each.value

  lifecycle {
    precondition {
      condition     = length(each.value) <= 20480
      error_message = "The rendered table bucket policy is ${length(each.value)} bytes. Allowed: at most 20480 (20 KB, the S3 Tables policy limit). Reduce readers, writers or statements."
    }
  }
}
