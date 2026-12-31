module "logs" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create && var.logs.bucket == null ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-cloudfront"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/cloudfront/${local.rendered_name}"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.logs.retention_in_days
}

resource "aws_cloudwatch_log_delivery_source" "this" {
  count = var.logs.create ? 1 : 0

  name         = "${local.rendered_name}-cloudfront"
  log_type     = "ACCESS_LOGS"
  resource_arn = local.distribution_arn
  tags         = local.tags
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  count = var.logs.create ? 1 : 0

  name          = "${local.rendered_name}-cloudfront"
  output_format = var.logs.format
  tags          = local.tags

  delivery_destination_configuration {
    destination_resource_arn = var.logs.bucket != null ? var.logs.bucket.arn : module.logs[0].arn
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  count = var.logs.create ? 1 : 0

  delivery_source_name     = aws_cloudwatch_log_delivery_source.this[0].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.this[0].arn
  tags                     = local.tags

  s3_delivery_configuration = var.logs.bucket == null ? null : [{
    suffix_path                 = "${var.logs.bucket.prefix == null ? "" : "${var.logs.bucket.prefix}/"}{DistributionId}/{yyyy}/{MM}/{dd}"
    enable_hive_compatible_path = false
  }]

  lifecycle {
    replace_triggered_by = [aws_cloudwatch_log_delivery_source.this[0].resource_arn]
  }
}

module "realtime_role" {
  source   = "../../security/iam/role"
  for_each = var.realtime_logs

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-cdn-logs-${each.key}"
  description              = "Lets CloudFront write the requests of ${local.rendered_name} to a Kinesis stream."
  tags                     = var.tags
  trusted_services         = ["cloudfront.amazonaws.com"]
  trust_conditions         = { "cloudfront.amazonaws.com" = { source_accounts = [data.aws_caller_identity.current.account_id] } }
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = {
    write = {
      json = jsonencode({
        Version = "2012-10-17"
        Statement = concat(
          [{ Sid = "WriteStream", Effect = "Allow", Action = ["kinesis:DescribeStreamSummary", "kinesis:DescribeStream", "kinesis:PutRecord", "kinesis:PutRecords"], Resource = [each.value.stream_arn] }],
          [for key in each.value.kms_key_arn[*] : { Sid = "UseKey", Effect = "Allow", Action = ["kms:GenerateDataKey"], Resource = [key] }],
        )
      })
    }
  }
}

resource "aws_cloudfront_realtime_log_config" "this" {
  for_each = var.realtime_logs

  name          = "${local.rendered_name}-${each.key}"
  sampling_rate = each.value.sample_percent
  fields        = each.value.fields

  endpoint {
    stream_type = "Kinesis"

    kinesis_stream_config {
      role_arn   = module.realtime_role[each.key].arn
      stream_arn = each.value.stream_arn
    }
  }

  depends_on = [module.realtime_role]

  # The site stops using it first. AWS refuses to delete what a site still uses.
  lifecycle {
    create_before_destroy = true
  }
}
