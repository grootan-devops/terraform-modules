locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  # IAM role names are 64 characters at most. Long names truncate to 58 characters plus a
  # 5-character MD5 of the full name (standard 12).
  role_name = length("${local.rendered_name}-config") <= 64 ? "${local.rendered_name}-config" : "${substr(local.rendered_name, 0, 58)}-${substr(md5(local.rendered_name), 0, 5)}"

  key_prefix = var.delivery_key_prefix == null ? "" : "${var.delivery_key_prefix}/"

  config_principal = [{ type = "Service", identifiers = ["config.amazonaws.com"] }]

  # Bucket statements in the storage/s3/standard policy_statements shape.
  bucket_policy_statements = {
    ConfigBucketPermissionsCheck = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = local.config_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
      ]
    }
    ConfigBucketDelivery = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/${local.key_prefix}AWSLogs/${local.account_id}/Config/*"]
      principals        = local.config_principal
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
      ]
    }
  }

  delivery_bucket_arn = "arn:${local.partition}:s3:::${var.delivery_bucket_name}"

  # The recorder role writes to its own delivery prefix only.
  delivery_object_arn = "${local.delivery_bucket_arn}/${local.key_prefix}AWSLogs/${local.account_id}/Config/*"

  recorder_policy = {
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "BucketAclForDelivery"
          Effect   = "Allow"
          Action   = ["s3:GetBucketAcl"]
          Resource = local.delivery_bucket_arn
        },
        {
          Sid       = "DeliverToPrefix"
          Effect    = "Allow"
          Action    = ["s3:PutObject"]
          Resource  = local.delivery_object_arn
          Condition = { StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" } }
        },
        {
          Sid      = "EncryptDeliveries"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = data.aws_kms_key.this.arn
        },
      ],
      var.sns_topic_arn == null ? [] : [
        {
          Sid      = "PublishChanges"
          Effect   = "Allow"
          Action   = ["sns:Publish"]
          Resource = var.sns_topic_arn
        },
      ],
    )
  }
}
