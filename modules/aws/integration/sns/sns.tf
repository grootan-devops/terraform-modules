resource "aws_sns_topic" "this" {
  name              = local.topic_name
  kms_master_key_id = var.kms_key_arn

  maximum_message_size = var.topic.maximum_message_size
  signature_version    = var.topic.signature_version
  tracing_config       = var.topic.tracing_config

  # FIFO-only arguments are null on a standard topic. On a FIFO topic the throughput scope
  # is set explicitly (AWS default Topic) so it is never left unmanaged.
  fifo_topic                  = var.fifo.enabled
  content_based_deduplication = var.fifo.enabled ? var.fifo.content_based_deduplication : null
  fifo_throughput_scope       = var.fifo.enabled ? coalesce(var.fifo.throughput_scope, "Topic") : null
  archive_policy = var.fifo.enabled && var.fifo.archive_retention_days != null ? jsonencode({
    MessageRetentionPeriod = tostring(var.fifo.archive_retention_days)
  }) : null

  tags = merge(local.tags, {
    Name = local.topic_name
  })

  lifecycle {
    precondition {
      condition     = length(local.foreign_arns) == 0
      error_message = "Subscriber, dead-letter queue and CloudWatch or Backup publisher ARNs must be in partition ${data.aws_partition.current.partition}, account ${local.account_id} and Region ${data.aws_region.current.region}. Offending: ${jsonencode(local.foreign_arns)}. Cross-account and cross-Region subscriptions need extra providers and are out of scope."
    }
  }
}
