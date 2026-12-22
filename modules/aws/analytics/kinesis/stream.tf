resource "aws_kinesis_stream" "this" {
  name = local.rendered_name
  # Fixed at the 24-hour minimum: retention above 24 hours is the paid extended-retention option,
  # which the module does not offer (owner rule).
  retention_period          = 24
  shard_count               = var.capacity.mode == "provisioned" ? var.capacity.shard_count : null
  shard_level_metrics       = var.stream.shard_level_metrics
  max_record_size_in_kib    = var.stream.max_record_size_in_kib
  enforce_consumer_deletion = var.stream.enforce_consumer_deletion

  # Encryption is mandatory: always the caller's customer managed key, in its ARN form.
  encryption_type = "KMS"
  kms_key_id      = data.aws_kms_key.this.arn

  stream_mode_details {
    stream_mode = local.stream_mode
  }

  tags = local.tags

  lifecycle {
    # The module never sets warm throughput (a premium option). The provider reads the stream's
    # WarmThroughput.CurrentMiBps back into this attribute whenever AWS returns it, which would
    # otherwise plan a change against the null configuration.
    ignore_changes = [warm_throughput_mib_ps]
  }
}
