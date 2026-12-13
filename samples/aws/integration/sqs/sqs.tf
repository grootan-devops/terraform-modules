
###############################################################################
# Source queue
###############################################################################

resource "aws_sqs_queue" "this" {
  name                              = local.queue_name
  fifo_queue                        = var.queue.fifo_queue
  content_based_deduplication       = var.queue.fifo_queue ? var.queue.content_based_deduplication : null
  deduplication_scope               = var.queue.deduplication_scope
  fifo_throughput_limit             = var.queue.fifo_throughput_limit
  visibility_timeout_seconds        = var.queue.visibility_timeout_seconds
  message_retention_seconds         = var.queue.message_retention_seconds
  max_message_size                  = var.queue.max_message_size
  delay_seconds                     = var.queue.delay_seconds
  receive_wait_time_seconds         = var.queue.receive_wait_time_seconds
  kms_master_key_id                 = local.kms_key_arn
  sqs_managed_sse_enabled           = local.kms_key_arn == null ? true : null
  kms_data_key_reuse_period_seconds = var.queue.kms_data_key_reuse_period_seconds

  tags = local.tags

  lifecycle {
    precondition {
      condition     = length(local.dlq_name) <= 80
      error_message = "Queue name ${local.dlq_name} is longer than the SQS limit of 80 characters (including -dlq). Shorten application or name."
    }
  }
}


###############################################################################
# Dead-letter queue (8a.1). Same FIFO setting, key and visibility timeout as the
# source queue. Retention is the recovery window (dlq.message_retention_seconds).
###############################################################################

resource "aws_sqs_queue" "dlq" {
  name                              = local.dlq_name
  fifo_queue                        = var.queue.fifo_queue
  content_based_deduplication       = var.queue.fifo_queue ? var.queue.content_based_deduplication : null
  deduplication_scope               = var.queue.deduplication_scope
  fifo_throughput_limit             = var.queue.fifo_throughput_limit
  visibility_timeout_seconds        = var.queue.visibility_timeout_seconds
  message_retention_seconds         = var.dlq.message_retention_seconds
  max_message_size                  = var.queue.max_message_size
  delay_seconds                     = 0
  receive_wait_time_seconds         = var.queue.receive_wait_time_seconds
  kms_master_key_id                 = local.kms_key_arn
  sqs_managed_sse_enabled           = local.kms_key_arn == null ? true : null
  kms_data_key_reuse_period_seconds = var.queue.kms_data_key_reuse_period_seconds

  tags = merge(local.tags, {
    Name = local.dlq_name
  })

  lifecycle {
    precondition {
      condition     = var.dlq.message_retention_seconds >= var.queue.message_retention_seconds
      error_message = "dlq.message_retention_seconds (${var.dlq.message_retention_seconds}) must be at least queue.message_retention_seconds (${var.queue.message_retention_seconds}). Messages keep their original enqueue time in the DLQ, so a shorter DLQ retention deletes them early."
    }
  }
}


# Separate resources, not the inline redrive_policy / redrive_allow_policy
# arguments: the provider drift-detects the inline ones only when configured.
resource "aws_sqs_queue_redrive_policy" "this" {
  queue_url = aws_sqs_queue.this.id
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.dlq.max_receive_count
  })
}


resource "aws_sqs_queue_redrive_allow_policy" "this" {
  queue_url = aws_sqs_queue.dlq.id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.this.arn]
  })
}


###############################################################################
# Queue policies (producers contract + TLS enforcement). Built with jsonencode so
# "Version" is explicit: the provider docs warn that aws_sqs_queue_policy can hang
# without "Version": "2012-10-17".
###############################################################################

resource "aws_sqs_queue_policy" "this" {
  queue_url = aws_sqs_queue.this.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [merge(local.deny_insecure_transport, {
        Resource = aws_sqs_queue.this.arn
      })],
      length(local.producer_arns.sns) > 0 ? [{
        Sid    = "AllowSnsSendMessage"
        Effect = "Allow"
        Principal = {
          Service = "sns.amazonaws.com"
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.this.arn
        Condition = {
          ArnEquals = {
            "aws:SourceArn" = local.producer_arns.sns
          }
        }
      }] : [],
      length(local.producer_arns.eventbridge) > 0 ? [{
        Sid    = "AllowEventBridgeSendMessage"
        Effect = "Allow"
        Principal = {
          Service = "events.amazonaws.com"
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.this.arn
        Condition = {
          ArnEquals = {
            "aws:SourceArn" = local.producer_arns.eventbridge
          }
        }
      }] : [],
      length(local.producer_arns.s3) > 0 ? [{
        Sid    = "AllowS3SendMessage"
        Effect = "Allow"
        Principal = {
          Service = "s3.amazonaws.com"
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.this.arn
        Condition = {
          ArnEquals = {
            "aws:SourceArn" = local.producer_arns.s3
          }
        }
      }] : [],
      length(local.producer_arns.iam_role) > 0 ? [{
        Sid    = "AllowRoleSendMessage"
        Effect = "Allow"
        Principal = {
          AWS = local.producer_arns.iam_role
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.this.arn
      }] : [],
      length(local.consumer_role_arns) > 0 ? [{
        Sid    = "AllowConsumers"
        Effect = "Allow"
        Principal = {
          AWS = local.consumer_role_arns
        }
        Action   = local.consumer_sqs_actions
        Resource = aws_sqs_queue.this.arn
      }] : [],
      [for s in var.queue_policy_statements : merge({
        Sid       = s.sid
        Effect    = s.effect
        Principal = { (s.principal.type) = s.principal.identifiers }
        Action    = s.actions
        Resource  = aws_sqs_queue.this.arn
      }, s.condition == null ? {} : { Condition = s.condition })],
    )
  })
}


resource "aws_sqs_queue_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [merge(local.deny_insecure_transport, {
      Resource = aws_sqs_queue.dlq.arn
    })]
  })
}
