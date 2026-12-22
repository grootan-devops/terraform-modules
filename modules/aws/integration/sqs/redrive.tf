resource "aws_sqs_queue_redrive_policy" "this" {
  queue_url      = aws_sqs_queue.this.url
  redrive_policy = local.redrive_policy

  lifecycle {
    # SQS needs the dead-letter queue in the same account and Region as the source queue.
    # Fields 0 to 4 of both ARNs are arn, partition, sqs, Region and account.
    precondition {
      condition     = try(slice(split(":", var.dead_letter_queue_arn), 0, 5) == slice(split(":", aws_sqs_queue.this.arn), 0, 5), false)
      error_message = "dead_letter_queue_arn ${var.dead_letter_queue_arn} is in partition, Region and account ${try(join(":", slice(split(":", var.dead_letter_queue_arn), 1, 5)), "unknown")}, but the queue ${aws_sqs_queue.this.arn} is in ${try(join(":", slice(split(":", aws_sqs_queue.this.arn), 1, 5)), "unknown")}. Allowed: a dead-letter queue in the same partition, account and Region as the queue."
    }
  }
}
