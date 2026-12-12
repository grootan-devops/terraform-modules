
###############################################################################
# Source queue
###############################################################################

resource "aws_sqs_queue" "this" {
  count = var.create ? 1 : 0

  name                              = local.queue_name
  fifo_queue                        = var.queue.fifo_queue
  content_based_deduplication       = local.is_fifo ? var.queue.content_based_deduplication : null
  deduplication_scope               = var.queue.deduplication_scope
  fifo_throughput_limit             = var.queue.fifo_throughput_limit
  visibility_timeout_seconds        = var.queue.visibility_timeout_seconds
  message_retention_seconds         = var.queue.message_retention_seconds
  max_message_size                  = var.queue.max_message_size
  delay_seconds                     = var.queue.delay_seconds
  receive_wait_time_seconds         = var.queue.receive_wait_time_seconds
  kms_master_key_id                 = local.kms_key_arn
  kms_data_key_reuse_period_seconds = var.queue.kms_data_key_reuse_period_seconds
  # sqs_managed_sse_enabled is not set: it conflicts with kms_master_key_id, and
  # the CMK is always set (AWS managed key fallback is prohibited, docs/AWS.md).

  tags = merge(local.tags, { Name = local.queue_name })

  lifecycle {
    precondition {
      condition     = length(local.dlq_name) <= 80
      error_message = "Queue name ${local.dlq_name} is longer than the SQS limit of 80 characters (including -dlq and .fifo). Shorten application or name."
    }
    precondition {
      condition     = !local.is_prod || var.alarms.sns_topic_arn != null
      error_message = "prod requires alarms.sns_topic_arn. Create an SNS topic and pass its ARN."
    }
    precondition {
      condition     = !local.is_prod || var.dlq.create
      error_message = "prod requires a dead-letter queue. Remove dlq.create = false."
    }
    precondition {
      condition     = !local.is_prod || local.dlq_message_retention_seconds == local.sqs_max_retention_seconds
      error_message = "prod requires the DLQ to keep messages for the 14-day SQS maximum. Remove backup.dlq_message_retention_seconds or set it to 1209600."
    }
  }
}


###############################################################################
# Dead-letter queue (8a.1). Same FIFO setting, key and visibility timeout as the
# source queue. Retention is the recovery window (backup.dlq_message_retention_seconds).
###############################################################################

resource "aws_sqs_queue" "dlq" {
  count = local.create_dlq ? 1 : 0

  name                              = local.dlq_name
  fifo_queue                        = var.queue.fifo_queue
  content_based_deduplication       = local.is_fifo ? var.queue.content_based_deduplication : null
  visibility_timeout_seconds        = var.queue.visibility_timeout_seconds
  message_retention_seconds         = local.dlq_message_retention_seconds
  max_message_size                  = var.queue.max_message_size
  delay_seconds                     = 0
  receive_wait_time_seconds         = var.queue.receive_wait_time_seconds
  kms_master_key_id                 = local.kms_key_arn
  kms_data_key_reuse_period_seconds = var.queue.kms_data_key_reuse_period_seconds

  tags = merge(local.tags, { Name = local.dlq_name })

  lifecycle {
    precondition {
      condition     = local.dlq_message_retention_seconds >= var.queue.message_retention_seconds
      error_message = "backup.dlq_message_retention_seconds (${local.dlq_message_retention_seconds}) must be at least queue.message_retention_seconds (${var.queue.message_retention_seconds}). Messages keep their original enqueue time in the DLQ, so a shorter DLQ retention deletes them early."
    }
  }
}


# Separate resources, not the inline redrive_policy / redrive_allow_policy
# arguments: the provider drift-detects the inline ones only when configured.
resource "aws_sqs_queue_redrive_policy" "this" {
  count = local.create_dlq ? 1 : 0

  queue_url = aws_sqs_queue.this[0].id
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq[0].arn
    maxReceiveCount     = var.dlq.max_receive_count
  })
}


resource "aws_sqs_queue_redrive_allow_policy" "this" {
  count = local.create_dlq ? 1 : 0

  queue_url = aws_sqs_queue.dlq[0].id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.this[0].arn]
  })
}
