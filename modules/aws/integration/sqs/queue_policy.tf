resource "aws_sqs_queue_policy" "this" {
  queue_url = aws_sqs_queue.this.url
  policy    = local.queue_policy

  lifecycle {
    precondition {
      condition     = length(local.queue_policy) <= 8192
      error_message = "The rendered queue policy is ${length(local.queue_policy)} bytes. Allowed: at most 8192 bytes per SQS policy. Reduce producers, event_sources or queue_policy_statements principals."
    }
  }
}
