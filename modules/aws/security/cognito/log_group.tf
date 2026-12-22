resource "aws_cloudwatch_log_group" "this" {
  for_each = local.logging_enabled ? { this = local.log_group_name } : {}

  name              = each.value
  retention_in_days = var.cloudwatch_logs.retention_in_days
  kms_key_id        = var.kms_key_arn
  log_group_class   = "STANDARD"

  tags = merge(local.tags, { Name = each.value })
}

resource "aws_cognito_log_delivery_configuration" "this" {
  for_each = local.logging_enabled ? { this = aws_cloudwatch_log_group.this["this"].arn } : {}

  user_pool_id = aws_cognito_user_pool.this.id

  log_configurations {
    event_source = "userNotification"
    log_level    = var.cloudwatch_logs.log_level

    cloud_watch_logs_configuration {
      log_group_arn = each.value
    }
  }

  log_configurations {
    event_source = "userAuthEvents"
    log_level    = var.cloudwatch_logs.log_level

    cloud_watch_logs_configuration {
      log_group_arn = each.value
    }
  }
}
