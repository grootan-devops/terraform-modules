resource "aws_cloudwatch_log_subscription_filter" "this" {
  for_each = var.subscription_filters

  name                      = "${local.rendered_name}-${each.key}"
  log_group_name            = aws_cloudwatch_log_group.this.name
  destination_arn           = each.value.destination_arn
  filter_pattern            = each.value.filter_pattern
  role_arn                  = each.value.role_arn
  distribution              = each.value.distribution
  emit_system_fields        = each.value.emit_system_fields
  apply_on_transformed_logs = each.value.apply_on_transformed_logs

  lifecycle {
    # PutSubscriptionFilter: Kinesis, Firehose and Lambda destinations belong to the same account.
    precondition {
      condition     = can(regex("^arn:[^:]+:logs:", each.value.destination_arn)) || split(":", each.value.destination_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "subscription_filters[\"${each.key}\"].destination_arn ${each.value.destination_arn} is in account ${split(":", each.value.destination_arn)[4]}; Kinesis, Firehose and Lambda destinations must be in the caller's account ${data.aws_caller_identity.current.account_id}. Use a CloudWatch Logs destination for cross-account delivery."
    }
    # A logical (cross-account) destination must be in the log group's Region.
    precondition {
      condition     = !can(regex("^arn:[^:]+:logs:", each.value.destination_arn)) || split(":", each.value.destination_arn)[3] == data.aws_region.current.region
      error_message = "subscription_filters[\"${each.key}\"].destination_arn ${each.value.destination_arn} is in Region ${split(":", each.value.destination_arn)[3]}; a CloudWatch Logs destination must be in the log group's Region ${data.aws_region.current.region}."
    }
  }
}
