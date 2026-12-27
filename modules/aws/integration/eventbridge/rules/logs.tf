module "log_group" {
  source = "../../../observability/cloudwatch/log-group"
  count  = var.bus_logs.create ? 1 : 0

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-event-bus"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/rules/${local.rendered_name}/event-bus"
  encryption        = var.encryption
  kms_key_arn       = var.kms_key_arn
  retention_in_days = var.bus_logs.retention_in_days

  producers = {
    eventbridge = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [local.account_id]
      source_arns     = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"]
    }
  }
}

resource "aws_cloudwatch_log_delivery_source" "this" {
  for_each = local.log_types

  name         = "${local.short_name}-rules-${lower(each.key)}"
  log_type     = "${each.key}_LOGS"
  resource_arn = aws_cloudwatch_event_bus.this[0].arn
  tags         = merge(local.tags, { Name = "${local.short_name}-rules-${lower(each.key)}" })
}

resource "aws_cloudwatch_log_delivery_destination" "this" {
  count = var.bus_logs.create ? 1 : 0

  name = "${local.short_name}-rules"
  tags = merge(local.tags, { Name = "${local.short_name}-rules" })

  delivery_destination_configuration {
    destination_resource_arn = module.log_group[0].arn
  }
}

resource "aws_cloudwatch_log_delivery" "this" {
  for_each = local.log_types

  delivery_source_name     = aws_cloudwatch_log_delivery_source.this[each.key].name
  delivery_destination_arn = aws_cloudwatch_log_delivery_destination.this[0].arn
  tags                     = merge(local.tags, { Name = "${local.short_name}-rules-${lower(each.key)}" })

  depends_on = [module.log_group]

  lifecycle {
    replace_triggered_by = [aws_cloudwatch_log_delivery_source.this[each.key].resource_arn]
  }
}
