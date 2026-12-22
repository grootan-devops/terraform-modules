# Sandbox helper: the caller-owned ALB log bucket. SSE-S3 default encryption (ALB logs do not
# support SSE-KMS) and the bucket policy passed in from the ALB module's
# access_logs_bucket_policy_statement_json output. With check_test_file = true it also reads the
# test file Elastic Load Balancing writes when access logging is enabled. Used only by
# tests/sandbox/integration.tftest.hcl.

terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

variable "bucket_name" {
  description = "Name of the sandbox log bucket to create."
  type        = string
}

variable "policy_json" {
  description = "Bucket policy document, taken from the ALB module's access_logs_bucket_policy_statement_json output."
  type        = string
}

variable "access_logs_prefix" {
  description = "Access-log prefix the load balancer uses; locates the test file."
  type        = string
  default     = "alb"
}

variable "check_test_file" {
  description = "Read <bucket>/<access_logs_prefix>/AWSLogs/<account>/ELBAccessLogTestFile. Set true only after the load balancer has enabled access logs; the read fails if the file is missing."
  type        = bool
  default     = false
}

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "logs" {
  bucket = var.bucket_name

  # Sandbox only: Elastic Load Balancing writes ELBAccessLogTestFile, so teardown must empty the bucket.
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "logs" {
  bucket = aws_s3_bucket.logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  bucket = aws_s3_bucket.logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "logs" {
  bucket = aws_s3_bucket.logs.id
  policy = var.policy_json

  depends_on = [aws_s3_bucket_public_access_block.logs]
}

# Location per the ALB access-logging guide: <bucket>/<prefix>/AWSLogs/<account>/ELBAccessLogTestFile.
data "aws_s3_object" "test_file" {
  count = var.check_test_file ? 1 : 0

  bucket = aws_s3_bucket.logs.bucket
  key    = "${var.access_logs_prefix}/AWSLogs/${data.aws_caller_identity.current.account_id}/ELBAccessLogTestFile"
}

output "bucket" {
  description = "Bucket name, available only after the policy and the encryption are in place."
  value       = aws_s3_bucket.logs.bucket

  depends_on = [
    aws_s3_bucket_policy.logs,
    aws_s3_bucket_server_side_encryption_configuration.logs,
  ]
}

output "test_file_key" {
  description = "Key of the test file that was found; null when check_test_file = false."
  value       = try(data.aws_s3_object.test_file[0].key, null)
}
