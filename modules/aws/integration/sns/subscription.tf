resource "aws_sns_topic_subscription" "this" {
  for_each = var.subscriptions

  topic_arn = aws_sns_topic.this.arn
  protocol  = local.subscription_protocols[each.key]
  endpoint  = each.value.endpoint_arn

  raw_message_delivery = each.value.raw_message_delivery
  filter_policy        = each.value.filter_policy
  filter_policy_scope  = each.value.filter_policy_scope

  redrive_policy = each.value.dead_letter_queue_arn == null ? null : jsonencode({
    deadLetterTargetArn = each.value.dead_letter_queue_arn
  })
}
