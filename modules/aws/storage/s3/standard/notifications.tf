resource "aws_lambda_permission" "this" {
  for_each = var.notifications.functions

  statement_id   = "${local.short_name}-s3-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", each.value.arn), 0, 7))
  qualifier      = try(split(":", each.value.arn)[7], null)
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.this.arn
  source_account = local.account_id
}

resource "aws_s3_bucket_notification" "this" {
  count = local.eventbridge || length(var.notifications.queues) + length(local.notification_topics) + length(var.notifications.functions) > 0 ? 1 : 0

  bucket      = aws_s3_bucket.this.id
  eventbridge = local.eventbridge

  dynamic "queue" {
    for_each = var.notifications.queues

    content {
      id            = queue.key
      queue_arn     = queue.value.arn
      events        = queue.value.events
      filter_prefix = queue.value.prefix
      filter_suffix = queue.value.suffix
    }
  }

  dynamic "topic" {
    for_each = local.notification_topics

    content {
      id            = topic.key
      topic_arn     = topic.value.arn
      events        = topic.value.events
      filter_prefix = topic.value.prefix
      filter_suffix = topic.value.suffix
    }
  }

  dynamic "lambda_function" {
    for_each = var.notifications.functions

    content {
      id                  = lambda_function.key
      lambda_function_arn = lambda_function.value.arn
      events              = lambda_function.value.events
      filter_prefix       = lambda_function.value.prefix
      filter_suffix       = lambda_function.value.suffix
    }
  }

  depends_on = [aws_lambda_permission.this, aws_s3_bucket_policy.this]
}
