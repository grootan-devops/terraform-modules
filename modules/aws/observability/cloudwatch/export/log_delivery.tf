resource "aws_cloudwatch_log_delivery_source" "this" {
  for_each = var.log_sources

  name         = "${local.rendered_name}-${each.key}"
  resource_arn = each.value.resource_arn
  log_type     = each.value.log_type
  tags         = local.tags

  lifecycle {
    precondition {
      condition     = contains(["", data.aws_caller_identity.current.account_id], split(":", each.value.resource_arn)[4])
      error_message = "log_sources[\"${each.key}\"].resource_arn must be in the account of the provider. This module works inside one account."
    }
    precondition {
      condition     = !startswith(each.value.resource_arn, "arn:aws:cloudfront:") || data.aws_region.current.region == "us-east-1"
      error_message = "log_sources[\"${each.key}\"] is a CloudFront distribution. Call this module with a provider for us-east-1. Got ${data.aws_region.current.region}."
    }
  }
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  for_each = var.log_destinations

  name                      = "${local.rendered_name}-${each.key}"
  delivery_destination_type = each.value.xray ? "XRAY" : null
  output_format             = each.value.output_format
  tags                      = local.tags

  dynamic "delivery_destination_configuration" {
    for_each = each.value.xray ? [] : [each.value.arn]

    content {
      destination_resource_arn = delivery_destination_configuration.value
    }
  }

  lifecycle {
    precondition {
      condition     = each.value.xray || contains(["", data.aws_caller_identity.current.account_id], split(":", coalesce(each.value.arn, "::::"))[4])
      error_message = "log_destinations[\"${each.key}\"].arn must be in the account of the provider. This module works inside one account."
    }
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  for_each = var.log_deliveries

  delivery_source_name     = split(":", aws_cloudwatch_log_delivery_source.this[each.value.source].arn)[6]
  delivery_destination_arn = each.value.destination_arn != null ? each.value.destination_arn : aws_cloudwatch_log_delivery_destination.this[each.value.destination].arn
  record_fields            = length(each.value.record_fields) > 0 ? each.value.record_fields : null
  field_delimiter          = each.value.field_delimiter
  tags                     = local.tags

  s3_delivery_configuration = each.value.s3 == null ? null : [{
    enable_hive_compatible_path = each.value.s3.hive_compatible_path
    suffix_path                 = each.value.s3.suffix_path
  }]
}

resource "aws_cloudwatch_log_delivery_destination_policy" "this" {
  for_each = { for label, destination in var.log_destinations : label => sort(destination.allowed_account_ids) if length(destination.allowed_account_ids) > 0 }

  delivery_destination_name = aws_cloudwatch_log_delivery_destination.this[each.key].name
  delivery_destination_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AllowCreateDelivery"
      Effect    = "Allow"
      Principal = { AWS = each.value }
      Action    = ["logs:CreateDelivery"]
      Resource  = aws_cloudwatch_log_delivery_destination.this[each.key].arn
    }]
  })
}
