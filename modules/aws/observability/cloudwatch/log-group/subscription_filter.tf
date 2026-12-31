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
    precondition {
      condition     = (each.value.function != null) == can(regex("^arn:[^:]+:lambda:", each.value.destination_arn))
      error_message = "subscription_filters[\"${each.key}\"]: a Lambda function needs function = true, which lets CloudWatch Logs call it, or false when you gave this right yourself. Other destinations take no function."
    }
    precondition {
      condition     = can(regex("^arn:[^:]+:logs:", each.value.destination_arn)) || split(":", each.value.destination_arn)[4] == data.aws_caller_identity.current.account_id
      error_message = "subscription_filters[\"${each.key}\"].destination_arn ${each.value.destination_arn} is in account ${split(":", each.value.destination_arn)[4]}; Kinesis, Firehose and Lambda destinations must be in the caller's account ${data.aws_caller_identity.current.account_id}. Use a CloudWatch Logs destination for cross-account delivery."
    }
    precondition {
      condition     = !can(regex("^arn:[^:]+:logs:", each.value.destination_arn)) || split(":", each.value.destination_arn)[3] == data.aws_region.current.region
      error_message = "subscription_filters[\"${each.key}\"].destination_arn ${each.value.destination_arn} is in Region ${split(":", each.value.destination_arn)[3]}; a CloudWatch Logs destination must be in the log group's Region ${data.aws_region.current.region}."
    }
  }

  depends_on = [aws_cloudwatch_log_transformer.this, aws_lambda_permission.this]
}

resource "aws_lambda_permission" "this" {
  for_each = { for key, filter in var.subscription_filters : key => filter.destination_arn if filter.function == true }

  statement_id   = "logs-${substr(md5(local.rendered_name), 0, 8)}-${each.key}"
  action         = "lambda:InvokeFunction"
  function_name  = join(":", slice(split(":", each.value), 0, 7))
  qualifier      = try(split(":", each.value)[7], null)
  principal      = "logs.${data.aws_partition.current.dns_suffix}"
  source_arn     = "${aws_cloudwatch_log_group.this.arn}:*"
  source_account = data.aws_caller_identity.current.account_id
}
