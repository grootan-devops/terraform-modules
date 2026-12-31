module "log_group" {
  source   = "../../observability/cloudwatch/log-group"
  for_each = toset(local.log_group_types)

  application       = var.application
  environment       = var.environment
  name              = "${var.name}-${replace(each.key, "_", "-")}-logs"
  tags              = var.tags
  log_group_name    = "/aws/vendedlogs/cognito/${local.rendered_name}/${replace(each.key, "_", "-")}"
  retention_in_days = var.user_pool_logs.retention_in_days
  encryption        = var.encryption
  kms_key_arn       = var.encryption == "customer_key" ? var.kms_key_arn : null
}

resource "aws_cognito_log_delivery_configuration" "this" {
  count = length(local.log_types) == 0 ? 0 : 1

  user_pool_id = aws_cognito_user_pool.this.id

  dynamic "log_configurations" {
    for_each = local.log_types

    content {
      event_source = local.log_sources[log_configurations.value].source
      log_level    = local.log_sources[log_configurations.value].level

      dynamic "cloud_watch_logs_configuration" {
        for_each = contains(local.log_group_types, log_configurations.value) ? [log_configurations.value] : []

        content {
          log_group_arn = module.log_group[cloud_watch_logs_configuration.value].arn
        }
      }

      dynamic "firehose_configuration" {
        for_each = log_configurations.value == "sign_ins" && local.log_receiver == "firehose" ? [var.user_pool_logs.sign_ins_destination.arn] : []

        content {
          stream_arn = firehose_configuration.value
        }
      }

      dynamic "s3_configuration" {
        for_each = log_configurations.value == "sign_ins" && local.log_receiver == "s3" ? [var.user_pool_logs.sign_ins_destination.arn] : []

        content {
          bucket_arn = s3_configuration.value
        }
      }
    }
  }
}
