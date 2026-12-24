mock_provider "aws" {
  mock_resource "aws_sqs_queue" {
    defaults = { arn = "arn:aws:sqs:us-east-1:111122223333:pipe-sbx" }
  }

  mock_resource "aws_kinesis_stream" {
    defaults = { arn = "arn:aws:kinesis:us-east-1:111122223333:stream/pipe-sbx" }
  }
}

run "helper" {
  command = apply

  assert {
    condition     = output.source_arn == "arn:aws:sqs:us-east-1:111122223333:pipe-sbx" && output.target_arn == output.source_arn && output.stream_arn == "arn:aws:kinesis:us-east-1:111122223333:stream/pipe-sbx"
    error_message = "The helper returns the queues and the stream."
  }

  assert {
    condition     = aws_sqs_queue.this["source"].sqs_managed_sse_enabled && aws_kinesis_stream.this.encryption_type == "KMS"
    error_message = "The queues and the stream must be encrypted."
  }
}
