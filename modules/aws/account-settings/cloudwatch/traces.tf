resource "aws_cloudwatch_log_resource_policy" "traces" {
  count = local.transaction_search ? 1 : 0

  policy_name = "${local.rendered_name}-transaction-search"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "TransactionSearchXRayAccess"
      Effect    = "Allow"
      Principal = { Service = "xray.amazonaws.com" }
      Action    = "logs:PutLogEvents"
      Resource  = ["${local.log_groups_arn}:aws/spans:*", "${local.log_groups_arn}:/aws/application-signals/data:*"]
      Condition = {
        ArnLike      = { "aws:SourceArn" = "arn:${data.aws_partition.current.partition}:xray:${local.arn_suffix}:*" }
        StringEquals = { "aws:SourceAccount" = local.account_id }
      }
    }]
  })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_xray_trace_segment_destination" "this" {
  count = var.transaction_search == null ? 0 : 1

  destination = local.transaction_search ? "CloudWatchLogs" : "XRay"

  depends_on = [aws_cloudwatch_log_resource_policy.traces]
}

resource "aws_xray_indexing_rule" "this" {
  count = local.transaction_search && try(var.transaction_search.indexed_percent, null) != null ? 1 : 0

  name = "Default"

  rule {
    probabilistic {
      desired_sampling_percentage = var.transaction_search.indexed_percent
    }
  }

  depends_on = [aws_xray_trace_segment_destination.this]
}
