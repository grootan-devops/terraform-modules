#trivy:ignore:AWS-0087
#trivy:ignore:AWS-0093
resource "aws_s3_bucket_public_access_block" "this" {
  bucket = aws_s3_bucket.this.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = var.public_read == null
  restrict_public_buckets = var.public_read == null

  depends_on = [aws_s3_bucket_ownership_controls.this]
}

resource "aws_s3_bucket_policy" "this" {
  bucket = aws_s3_bucket.this.id
  policy = local.bucket_policy

  lifecycle {
    precondition {
      condition     = length(local.bucket_policy) <= 20480
      error_message = "The bucket policy has ${length(local.bucket_policy)} characters. S3 allows 20,480. Use access_points: each one has a policy of its own."
    }

    precondition {
      condition     = length(distinct(local.policy_sids)) == length(local.policy_sids)
      error_message = "policy_statements use a label twice or one that the module needs itself. Labels in the policy: ${join(", ", local.policy_sids)}."
    }
  }

  depends_on = [aws_s3_bucket_public_access_block.this, aws_s3_bucket_server_side_encryption_configuration.this]
}
