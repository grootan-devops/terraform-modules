module "log_group" {
  source = "../../observability/cloudwatch/log-group"
  count  = var.logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-knowledge-base-sync"
  tags              = var.tags
  log_group_name    = local.log_group_name
  retention_in_days = var.logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn

  producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }

  metric_filters = local.count_failures ? {
    failed_documents = {
      pattern          = local.failure_pattern
      metric_name      = "FailedDocuments"
      metric_namespace = local.log_namespace
      metric_value     = "1"
    }
  } : {}
}

resource "aws_cloudwatch_log_delivery_source" "this" {
  for_each = local.deliveries

  name         = "${local.delivery_prefix}-knowledge-base-${each.key}"
  resource_arn = aws_bedrockagent_knowledge_base.this.arn
  log_type     = each.value
  tags         = local.tags
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  for_each = local.deliveries

  name                      = "${local.delivery_prefix}-knowledge-base-${each.key}"
  delivery_destination_type = each.key == "traces" ? "XRAY" : null
  output_format             = each.key == "traces" ? null : "json"
  tags                      = local.tags

  dynamic "delivery_destination_configuration" {
    for_each = each.key == "traces" ? [] : [module.log_group[0].arn]

    content {
      destination_resource_arn = delivery_destination_configuration.value
    }
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  for_each = local.deliveries

  delivery_source_name     = aws_cloudwatch_log_delivery_source.this[each.key].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.this[each.key].arn
  tags                     = local.tags

  lifecycle {
    replace_triggered_by = [aws_cloudwatch_log_delivery_source.this[each.key].resource_arn]
  }
}
