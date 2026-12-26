resource "aws_dynamodb_resource_policy" "this" {
  for_each = local.has_policy ? toset(concat(["table"], keys(var.replicas))) : toset([])

  region       = each.key == "table" ? null : each.key
  resource_arn = local.table_arns[each.key]
  policy       = local.table_policies[each.key]

  lifecycle {
    precondition {
      condition     = length(local.table_policies[each.key]) <= 20480
      error_message = "The policy of the table has ${length(local.table_policies[each.key])} characters. AWS allows 20,480."
    }
  }
}

resource "aws_dynamodb_resource_policy" "stream" {
  count = (var.stream == null ? 0 : length(var.stream.reader_arns)) > 0 ? 1 : 0

  resource_arn = aws_dynamodb_table.this.stream_arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "ReadStream"
      Effect    = "Allow"
      Principal = { AWS = sort(distinct(values(var.stream.reader_arns))) }
      Action    = local.stream_actions
      Resource  = aws_dynamodb_table.this.stream_arn
    }]
  })
}
