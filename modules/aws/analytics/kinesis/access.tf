resource "aws_kinesis_resource_policy" "stream" {
  count = length(local.stream_statements) > 0 ? 1 : 0

  resource_arn = aws_kinesis_stream.this.arn
  policy       = jsonencode({ Version = "2012-10-17", Statement = local.stream_statements })

  lifecycle {
    precondition {
      condition     = var.encryption == "customer_key" || length(local.other_accounts) == 0
      error_message = "Other accounts (${join(", ", local.other_accounts)}) cannot use the key of AWS, so they could not read or write a record. Use encryption = \"customer_key\"."
    }
  }
}

resource "aws_kinesis_resource_policy" "consumer" {
  for_each = local.shared_consumers

  resource_arn = aws_kinesis_stream_consumer.this[each.key].arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadAsConsumer"
      Effect    = "Allow"
      Principal = { AWS = sort(each.value.principal_arns) }
      Action    = local.actions.consumer
      Resource  = aws_kinesis_stream_consumer.this[each.key].arn
    }]
  })

  depends_on = [aws_kinesis_resource_policy.stream]
}
