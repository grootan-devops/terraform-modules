resource "aws_kinesis_stream_consumer" "this" {
  for_each = var.consumers

  name       = local.consumer_names[each.key]
  stream_arn = aws_kinesis_stream.this.arn

  tags = merge(local.tags, { Name = local.consumer_names[each.key] })
}
