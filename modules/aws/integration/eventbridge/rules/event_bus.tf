resource "aws_cloudwatch_event_bus" "this" {
  count = var.classic_bus == null ? 0 : 1

  name               = local.bus_name
  description        = var.classic_bus.description
  event_source_name  = var.classic_bus.partner_event_source
  kms_key_identifier = var.encryption == "customer_key" ? var.kms_key_arn : null
  tags               = local.tags

  log_config {
    level          = var.bus_logs.create ? var.bus_logs.level : "OFF"
    include_detail = var.bus_logs.create && var.bus_logs.include_detail ? "FULL" : "NONE"
  }

  dynamic "dead_letter_config" {
    for_each = var.classic_bus.dead_letter_queue == null ? [] : [var.classic_bus.dead_letter_queue]

    content {
      arn = dead_letter_config.value.arn
    }
  }

  lifecycle {
    postcondition {
      condition     = var.encryption == "customer_key" || try(length(self.kms_key_identifier), 0) == 0
      error_message = "The bus ${self.name} still uses the old KMS key. Keep that key. The README shows what to do, under What this module cannot set."
    }

    postcondition {
      condition     = var.classic_bus.dead_letter_queue != null || length(self.dead_letter_config) == 0
      error_message = "The bus ${self.name} still has the old dead-letter queue. The README shows what to do, under What this module cannot set."
    }
  }

  depends_on = [data.aws_kms_key.this]
}

resource "aws_cloudwatch_event_bus_policy" "this" {
  count = length(var.publishers) > 0 ? 1 : 0

  event_bus_name = aws_cloudwatch_event_bus.this[0].name
  policy         = local.bus_policy

  lifecycle {
    precondition {
      condition     = length(local.bus_policy) <= 10240
      error_message = "The policy of the bus has ${length(local.bus_policy)} characters. AWS allows 10,240. Use organization_id in place of many accounts."
    }
  }
}
