resource "aws_dynamodb_kinesis_streaming_destination" "this" {
  count = var.kinesis.enabled ? 1 : 0

  stream_arn = var.kinesis.stream_arn
  table_name = aws_dynamodb_table.this.name

  lifecycle {
    # L4: AWS requires the stream in the table's account and Region.
    precondition {
      condition     = split(":", var.kinesis.stream_arn)[1] == data.aws_partition.current.partition && split(":", var.kinesis.stream_arn)[3] == data.aws_region.current.region && split(":", var.kinesis.stream_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "kinesis.stream_arn ${var.kinesis.stream_arn} is not in partition ${data.aws_partition.current.partition}, Region ${data.aws_region.current.region} and account ${data.aws_caller_identity.current.account_id}. Allowed: a Kinesis data stream in the table's partition, Region and account."
    }
  }
}
