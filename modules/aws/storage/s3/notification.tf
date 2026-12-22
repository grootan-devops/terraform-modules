resource "aws_s3_bucket_notification" "this" {
  for_each = var.notifications.create ? toset(["this"]) : toset([])

  bucket      = aws_s3_bucket.this.id
  eventbridge = var.notifications.eventbridge

  dynamic "queue" {
    for_each = var.notifications.queues

    content {
      id            = queue.key
      queue_arn     = queue.value.arn
      events        = queue.value.events
      filter_prefix = queue.value.filter_prefix
      filter_suffix = queue.value.filter_suffix
    }
  }

  dynamic "topic" {
    for_each = var.notifications.topics

    content {
      id            = topic.key
      topic_arn     = topic.value.arn
      events        = topic.value.events
      filter_prefix = topic.value.filter_prefix
      filter_suffix = topic.value.filter_suffix
    }
  }

  dynamic "lambda_function" {
    for_each = var.notifications.lambda_functions

    content {
      id                  = lambda_function.key
      lambda_function_arn = lambda_function.value.arn
      events              = lambda_function.value.events
      filter_prefix       = lambda_function.value.filter_prefix
      filter_suffix       = lambda_function.value.filter_suffix
    }
  }

  lifecycle {
    # Field 3 of an SQS, SNS or Lambda ARN is its Region; S3 delivers only within its Region.
    precondition {
      condition     = alltrue([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.lambda_functions)) : split(":", target.arn)[3] == local.region])
      error_message = "notifications targets ${jsonencode([for target in concat(values(var.notifications.queues), values(var.notifications.topics), values(var.notifications.lambda_functions)) : target.arn if split(":", target.arn)[3] != local.region])} are outside the bucket's Region ${local.region}. Allowed: queues, topics and functions in ${local.region}."
    }
  }

  depends_on = [
    aws_s3_bucket_replication_configuration.this,
    aws_lambda_permission.this,
  ]
}
