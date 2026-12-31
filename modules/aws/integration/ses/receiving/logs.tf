module "log_group" {
  source   = "../../../observability/cloudwatch/log-group"
  for_each = local.log_types

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-ses-${each.key}-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/ses/${local.rendered_name}/${each.key}"
  retention_in_days = var.mail_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = local.kms_key_arn
}

resource "aws_cloudwatch_log_delivery_source" "this" {
  for_each = local.log_types

  name         = "${local.log_prefix}-ses-${each.key}"
  resource_arn = local.log_sources[each.key].arn
  log_type     = local.log_sources[each.key].type
  tags         = local.tags
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  for_each = local.log_types

  name          = "${local.log_prefix}-ses-${each.key}"
  output_format = "json"
  tags          = local.tags

  delivery_destination_configuration {
    destination_resource_arn = module.log_group[each.key].arn
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  for_each = local.log_types

  delivery_source_name     = aws_cloudwatch_log_delivery_source.this[each.key].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.this[each.key].arn
  tags                     = local.tags

  lifecycle {
    replace_triggered_by = [aws_cloudwatch_log_delivery_source.this[each.key].resource_arn]
  }
}
