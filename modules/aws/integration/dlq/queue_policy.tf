resource "aws_sqs_queue_policy" "this" {
  queue_url = aws_sqs_queue.this.url
  policy    = local.queue_policy

  lifecycle {
    precondition {
      condition     = length(local.queue_policy) <= 8192
      error_message = "The queue policy for ${aws_sqs_queue.this.name} is ${length(local.queue_policy)} bytes of minified JSON. Allowed: at most 8192 bytes (SQS policy size quota). Reduce producers or queue_policy_statements."
    }
  }
}
