resource "aws_sqs_queue" "dlq" {
  count = local.own_dead_letter_queue ? 1 : 0

  name                              = "${local.rendered_name}-dlq${local.suffix}"
  fifo_queue                        = var.fifo
  content_based_deduplication       = var.content_based_deduplication
  deduplication_scope               = local.deduplication_scope
  fifo_throughput_limit             = local.fifo_throughput_limit
  visibility_timeout_seconds        = var.visibility_timeout_seconds
  message_retention_seconds         = var.dead_letter_queue.message_retention_seconds
  delay_seconds                     = 0
  max_message_size                  = var.max_message_size
  receive_wait_time_seconds         = var.receive_wait_time_seconds
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = local.kms_data_key_reuse_period_seconds
  sqs_managed_sse_enabled           = var.encryption == "aws_key" ? true : null
  tags                              = merge(local.tags, { Name = "${local.rendered_name}-dlq" })

  depends_on = [data.aws_kms_key.this]
}

resource "aws_sqs_queue_policy" "dlq" {
  count = local.own_dead_letter_queue ? 1 : 0

  queue_url = aws_sqs_queue.dlq[0].url

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [merge(local.deny_without_tls, { Resource = aws_sqs_queue.dlq[0].arn })]
  })
}

resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  count = local.own_dead_letter_queue ? 1 : 0

  queue_url = aws_sqs_queue.dlq[0].url

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.this.arn]
  })
}

resource "aws_sqs_queue_redrive_policy" "this" {
  count = local.own_dead_letter_queue || var.dead_letter_queue.existing != null ? 1 : 0

  queue_url = aws_sqs_queue.this.url

  redrive_policy = jsonencode({
    deadLetterTargetArn = local.own_dead_letter_queue ? aws_sqs_queue.dlq[0].arn : var.dead_letter_queue.existing.arn
    maxReceiveCount     = var.dead_letter_queue.max_receive_count
  })

  lifecycle {
    precondition {
      condition     = var.dead_letter_queue.existing == null || strcontains(var.dead_letter_queue.existing.arn, ":sqs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:")
      error_message = "dead_letter_queue.existing.arn must be a queue in ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}: AWS wants both queues in one account and Region."
    }
  }
}
