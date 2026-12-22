resource "aws_s3files_file_system" "this" {
  bucket                = var.bucket_arn
  role_arn              = module.service_role.arn
  kms_key_id            = data.aws_kms_key.this.arn
  prefix                = var.file_system.prefix
  accept_bucket_warning = var.file_system.accept_bucket_warning
  tags                  = local.tags

  # S3 Files assumes the role during create, so the role and its inline policy must exist first.
  # IAM changes can take minutes to propagate; if create fails on the role, apply again.
  depends_on = [module.service_role]

  lifecycle {
    precondition {
      condition     = alltrue([for arn in concat([var.bucket_arn, var.kms_key_arn], var.bucket_kms_key_arns) : split(":", arn)[1] == data.aws_partition.current.partition])
      error_message = "ARNs in another partition than ${data.aws_partition.current.partition}: ${jsonencode([for arn in concat([var.bucket_arn, var.kms_key_arn], var.bucket_kms_key_arns) : arn if split(":", arn)[1] != data.aws_partition.current.partition])}. Allowed: bucket_arn, kms_key_arn and bucket_kms_key_arns in the current partition."
    }

    precondition {
      condition     = split(":", var.kms_key_arn)[3] == data.aws_region.current.region
      error_message = "kms_key_arn ${var.kms_key_arn} is in Region ${split(":", var.kms_key_arn)[3]}, but the file system is in ${data.aws_region.current.region}. Allowed: a key in the file system's Region."
    }

    precondition {
      condition     = alltrue([for arn in var.bucket_kms_key_arns : split(":", arn)[3] == data.aws_region.current.region])
      error_message = "bucket_kms_key_arns ${jsonencode([for arn in var.bucket_kms_key_arns : arn if split(":", arn)[3] != data.aws_region.current.region])} are not in ${data.aws_region.current.region}. Allowed: keys in the bucket's Region, which is the file system's Region."
    }

    precondition {
      condition     = data.aws_s3_bucket.this.bucket_region == data.aws_region.current.region
      error_message = "bucket_arn ${var.bucket_arn} is in Region ${data.aws_s3_bucket.this.bucket_region}, but the file system is in ${data.aws_region.current.region}. Allowed: a bucket in the file system's Region."
    }
  }
}

# A file system can be created in the misconfigured state (for example when the role cannot reach
# the bucket). This warns rather than blocks, so the apply that fixes the cause can still run.
check "file_system_status" {
  assert {
    condition     = aws_s3files_file_system.this.status == "available"
    error_message = "S3 Files file system ${local.rendered_name} has status ${aws_s3files_file_system.this.status}: ${coalesce(aws_s3files_file_system.this.status_message, "no status message")}. Check the service role policy, the bucket policy, bucket versioning and the key policies, then apply again."
  }
}
