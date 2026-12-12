
###############################################################################
# Consumer IAM (event_sources contract)
###############################################################################

resource "aws_iam_policy" "consumer" {
  for_each = local.consumer_policies

  name        = "${local.rendered_name}-sqs-consume-${each.key}"
  description = "Least-privilege consumer access to SQS queue ${local.queue_name} for event source ${each.key}."
  policy      = each.value
  tags        = merge(local.tags, { Name = "${local.rendered_name}-sqs-consume-${each.key}" })
}


resource "aws_iam_role_policy_attachment" "consumer" {
  for_each = local.consumer_attachments

  # The role name is the last path segment of the role ARN.
  role       = regex("[^/]+$", each.value.role_arn)
  policy_arn = aws_iam_policy.consumer[each.key].arn
}
