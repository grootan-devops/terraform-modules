module "access_log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.access_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-access-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/s3/${local.rendered_name}/access-logs"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.access_logs.retention_in_days

  producers = {
    s3 = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }
}

resource "aws_cloudwatch_log_delivery_source" "access_logs" {
  count = var.access_logs.create ? 1 : 0

  name         = "${local.short_name}-s3-access"
  log_type     = "S3_SERVER_ACCESS_LOGS"
  resource_arn = aws_s3_bucket.this.arn
  tags         = merge(local.tags, { Name = "${local.short_name}-s3-access" })

  depends_on = [aws_s3_bucket_policy.this]
}

resource "aws_cloudwatch_log_delivery_destination" "access_logs" {
  count = var.access_logs.create ? 1 : 0

  name = "${local.short_name}-s3-access"
  tags = merge(local.tags, { Name = "${local.short_name}-s3-access" })

  delivery_destination_configuration {
    destination_resource_arn = module.access_log_group[0].arn
  }
}

resource "aws_cloudwatch_log_delivery" "access_logs" {
  count = var.access_logs.create ? 1 : 0

  delivery_source_name     = split(":", aws_cloudwatch_log_delivery_source.access_logs[0].arn)[6]
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.access_logs[0].arn
  tags                     = merge(local.tags, { Name = "${local.short_name}-s3-access" })

  depends_on = [module.access_log_group]
}

resource "aws_s3_bucket_logging" "this" {
  count = var.access_logs.bucket != null ? 1 : 0

  bucket        = aws_s3_bucket.this.id
  target_bucket = var.access_logs.bucket.name
  target_prefix = var.access_logs.bucket.prefix

  target_object_key_format {
    partitioned_prefix {
      partition_date_source = "EventTime"
    }
  }

  lifecycle {
    precondition {
      condition     = var.access_logs.bucket.name != aws_s3_bucket.this.bucket
      error_message = "access_logs.bucket.name is this bucket. Each log file would make a new log entry, without end. Use another bucket."
    }
  }

  depends_on = [aws_s3_bucket_policy.this]
}
