
###############################################################################
# Consumer IAM (event_sources contract)
###############################################################################

resource "aws_iam_policy" "consumer" {
  for_each = var.event_sources

  name        = "${local.queue_name}-sqs-consume-${each.key}"
  description = "Least-privilege consumer access to SQS queue ${local.queue_name} for event source ${each.key}."
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "ConsumeQueue"
          Effect   = "Allow"
          Action   = local.consumer_sqs_actions
          Resource = aws_sqs_queue.this.arn
        },
      ],
      # Decrypt only when the queue uses a customer managed key (kms.create = true).
      local.kms_key_arn == null ? [] : [
        {
          Sid       = "DecryptQueueMessages"
          Effect    = "Allow"
          Action    = "kms:Decrypt"
          Resource  = local.kms_key_arn
          Condition = local.via_sqs
        },
      ],
    )
  })

  tags = merge(local.tags, {
    Name = "${local.queue_name}-sqs-consume-${each.key}"
  })
}


resource "aws_iam_role_policy_attachment" "consumer" {
  # Attach only to roles in this account. Roles in another account get the policy
  # through consumer_policy_arns (output) and attach it there.
  for_each = {
    for key, role_arn in var.event_sources : key => role_arn
    if split(":", role_arn)[4] == data.aws_caller_identity.current.account_id
  }

  # The role name is the last path segment of the role ARN.
  role       = regex("[^/]+$", each.value)
  policy_arn = aws_iam_policy.consumer[each.key].arn
}
