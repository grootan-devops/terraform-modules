#trivy:ignore:AWS-0136
resource "aws_sns_topic" "this" {
  name                 = local.topic_name
  display_name         = var.display_name
  kms_master_key_id    = var.encryption == "customer_key" ? var.kms_key_arn : "alias/aws/sns"
  maximum_message_size = var.maximum_message_size
  signature_version    = 2
  tracing_config       = var.tracing
  delivery_policy      = local.topic_delivery_policy
  tags                 = merge(local.tags, { Name = local.topic_name })

  fifo_topic                  = var.fifo.enabled
  content_based_deduplication = var.fifo.content_based_deduplication
  fifo_throughput_scope       = var.fifo.enabled ? var.fifo.throughput_scope : null
  archive_policy              = var.fifo.archive_retention_days == null ? null : jsonencode({ MessageRetentionPeriod = tostring(var.fifo.archive_retention_days) })

  lambda_failure_feedback_role_arn      = local.log_role_arns["lambda"]
  lambda_success_feedback_role_arn      = local.log_role_arns["lambda"]
  lambda_success_feedback_sample_rate   = local.log_sample_rates["lambda"]
  sqs_failure_feedback_role_arn         = local.log_role_arns["sqs"]
  sqs_success_feedback_role_arn         = local.log_role_arns["sqs"]
  sqs_success_feedback_sample_rate      = local.log_sample_rates["sqs"]
  firehose_failure_feedback_role_arn    = local.log_role_arns["firehose"]
  firehose_success_feedback_role_arn    = local.log_role_arns["firehose"]
  firehose_success_feedback_sample_rate = local.log_sample_rates["firehose"]
  http_failure_feedback_role_arn        = local.log_role_arns["https"]
  http_success_feedback_role_arn        = local.log_role_arns["https"]
  http_success_feedback_sample_rate     = local.log_sample_rates["https"]

  depends_on = [data.aws_kms_key.this, module.delivery_log_groups, module.delivery_log_role]
}

resource "aws_sns_topic_policy" "this" {
  arn    = aws_sns_topic.this.arn
  policy = local.topic_policy

  lifecycle {
    precondition {
      condition     = var.alarms.sns_topic_arn != local.topic_arn
      error_message = "alarms.sns_topic_arn is this topic itself. An alarm about failed messages needs another topic."
    }
  }
}
