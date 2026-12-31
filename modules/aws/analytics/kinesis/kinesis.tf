resource "aws_kinesis_stream" "this" {
  name                      = local.rendered_name
  shard_count               = local.provisioned ? local.shards : null
  warm_throughput_mib_ps    = var.capacity.warm_mib_per_second
  retention_period          = var.retention_hours
  max_record_size_in_kib    = var.max_record_kib
  encryption_type           = "KMS"
  kms_key_id                = var.encryption == "customer_key" ? data.aws_kms_key.this[0].arn : "alias/aws/kinesis"
  enforce_consumer_deletion = var.delete_with_consumers
  shard_level_metrics       = var.shard_metrics
  tags                      = local.tags

  stream_mode_details {
    stream_mode = var.capacity.mode == "provisioned" ? "PROVISIONED" : "ON_DEMAND"
  }

  lifecycle {
    ignore_changes = [name]

    postcondition {
      condition     = self.name == local.rendered_name
      error_message = "This call has the stream ${self.name}, and the inputs now ask for ${local.rendered_name}. A new name would delete the stream with its records. Take the old application, environment and name back, or make another module call and move writers and readers."
    }
  }
}

resource "aws_kinesis_stream_consumer" "this" {
  for_each = var.consumers

  name       = "${aws_kinesis_stream.this.name}-${each.key}"
  stream_arn = aws_kinesis_stream.this.arn
  tags       = merge(local.tags, { Name = "${local.rendered_name}-${each.key}" })
}
