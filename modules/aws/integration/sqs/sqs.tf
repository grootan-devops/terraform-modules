resource "aws_sqs_queue" "this" {
  name                              = local.queue_name
  fifo_queue                        = var.queue.fifo
  content_based_deduplication       = var.queue.content_based_deduplication
  deduplication_scope               = var.queue.deduplication_scope
  fifo_throughput_limit             = var.queue.fifo_throughput_limit
  visibility_timeout_seconds        = var.queue.visibility_timeout_seconds
  message_retention_seconds         = var.queue.message_retention_seconds
  delay_seconds                     = var.queue.delay_seconds
  max_message_size                  = var.queue.max_message_size
  receive_wait_time_seconds         = var.queue.receive_wait_time_seconds
  kms_master_key_id                 = data.aws_kms_key.this.arn
  kms_data_key_reuse_period_seconds = var.queue.kms_data_key_reuse_period_seconds
  tags                              = local.tags
}
