resource "aws_sqs_queue_redrive_allow_policy" "this" {
  queue_url = aws_sqs_queue.this.url

  # Sorted and distinct, so reordering the input does not change the policy.
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = sort(distinct(var.source_queue_arns))
  })

  lifecycle {
    # Compares partition, Region and account (ARN fields 1, 3 and 4).
    precondition {
      condition = alltrue([
        for arn in var.source_queue_arns : format("%s:%s:%s", split(":", arn)[1], split(":", arn)[3], split(":", arn)[4]) == format("%s:%s:%s", split(":", aws_sqs_queue.this.arn)[1], split(":", aws_sqs_queue.this.arn)[3], split(":", aws_sqs_queue.this.arn)[4])
      ])
      error_message = "source_queue_arns ${jsonencode([for arn in var.source_queue_arns : arn if format("%s:%s:%s", split(":", arn)[1], split(":", arn)[3], split(":", arn)[4]) != format("%s:%s:%s", split(":", aws_sqs_queue.this.arn)[1], split(":", aws_sqs_queue.this.arn)[3], split(":", aws_sqs_queue.this.arn)[4])])} are not in the partition, Region and account of this DLQ (${aws_sqs_queue.this.arn}). Allowed: source queues in the same partition, Region and account as their dead-letter queue."
    }
  }
}
