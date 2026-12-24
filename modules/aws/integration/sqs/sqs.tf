resource "aws_sqs_queue" "this" {
  name                              = "${local.rendered_name}${local.suffix}"
  fifo_queue                        = var.fifo
  content_based_deduplication       = var.content_based_deduplication
  deduplication_scope               = local.deduplication_scope
  fifo_throughput_limit             = local.fifo_throughput_limit
  visibility_timeout_seconds        = var.visibility_timeout_seconds
  message_retention_seconds         = var.message_retention_seconds
  delay_seconds                     = var.delay_seconds
  max_message_size                  = var.max_message_size
  receive_wait_time_seconds         = var.receive_wait_time_seconds
  kms_master_key_id                 = var.kms_key_arn
  kms_data_key_reuse_period_seconds = local.kms_data_key_reuse_period_seconds
  sqs_managed_sse_enabled           = var.encryption == "aws_key" ? true : null
  tags                              = local.tags

  depends_on = [data.aws_kms_key.this]
}
