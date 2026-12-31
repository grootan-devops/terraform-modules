resource "aws_lambda_permission" "this" {
  for_each = local.lambda_subscriptions

  region        = split(":", each.value.endpoint_arn)[3]
  statement_id  = local.statement_ids[each.key]
  action        = "lambda:InvokeFunction"
  function_name = join(":", slice(split(":", each.value.endpoint_arn), 0, 7))
  qualifier     = try(split(":", each.value.endpoint_arn)[7], null)
  principal     = each.value.sns_principal
  source_arn    = aws_sns_topic.this.arn
}

resource "aws_sns_topic_subscription" "this" {
  for_each = var.subscriptions

  topic_arn                       = aws_sns_topic.this.arn
  protocol                        = each.value.protocol
  endpoint                        = contains(local.arn_protocols, each.value.protocol) ? each.value.endpoint_arn : each.value.endpoint
  raw_message_delivery            = each.value.raw_message_delivery
  filter_policy                   = each.value.filter_policy
  filter_policy_scope             = each.value.filter_policy_scope
  delivery_policy                 = local.subscription_delivery_policies[each.key]
  endpoint_auto_confirms          = each.value.auto_confirm
  confirmation_timeout_in_minutes = each.value.confirm_timeout_in_minutes
  subscription_role_arn           = each.value.protocol == "firehose" ? local.firehose_role_arn : null
  redrive_policy                  = each.value.dead_letter_queue_arn == null ? null : jsonencode({ deadLetterTargetArn = each.value.dead_letter_queue_arn })
  replay_policy                   = local.replay_policies[each.key]

  lifecycle {
    precondition {
      condition     = !contains(local.arn_protocols, each.value.protocol) || try(split(":", each.value.endpoint_arn)[1] == data.aws_partition.current.partition && split(":", each.value.endpoint_arn)[4] == data.aws_caller_identity.current.account_id, false)
      error_message = "subscriptions[\"${each.key}\"].endpoint_arn must be in account ${data.aws_caller_identity.current.account_id}. Another account must subscribe itself: allow it SNS:Subscribe in policy_statements, see Accounts and Regions in the README."
    }

    precondition {
      condition     = each.value.protocol != "firehose" || try(split(":", each.value.endpoint_arn)[3] == data.aws_region.current.region, false)
      error_message = "subscriptions[\"${each.key}\"].endpoint_arn must be a Firehose stream in ${data.aws_region.current.region}. Only queues and functions can be in another Region."
    }

    precondition {
      condition     = each.value.dead_letter_queue_arn == null || try(split(":", each.value.dead_letter_queue_arn)[3] == data.aws_region.current.region && split(":", each.value.dead_letter_queue_arn)[4] == data.aws_caller_identity.current.account_id, false)
      error_message = "subscriptions[\"${each.key}\"].dead_letter_queue_arn must be a queue in account ${data.aws_caller_identity.current.account_id} and Region ${data.aws_region.current.region}, where the topic is."
    }
  }

  depends_on = [aws_lambda_permission.this, aws_sns_topic_policy.this, module.firehose_role]
}
