locals {
  clear_hint = "Clear it once with the command in the README under \"Settings that were there before\", then apply again."

  log_group_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group"
  log_group_name       = "sns/${terraform_data.location.output.region}/${terraform_data.location.output.account_id}/DirectPublishToPhoneNumber"

  log_group_names = var.delivery_logs.create ? {
    success = local.log_group_name
    failure = "${local.log_group_name}/Failure"
  } : {}

  delivery_log_role_arn = var.delivery_logs.role == null ? one(module.delivery_log_role[*].arn) : var.delivery_logs.role.arn

  delivery_log_statements = {
    WriteLogs = {
      actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      resources = ["${local.log_group_arn_prefix}:sns/${data.aws_region.current.region}/${data.aws_caller_identity.current.account_id}/*"]
    }
  }

  alarm_keys = ["spend", "success_rate"]

  thresholds = merge({ spend = var.monthly_spend_limit * 0.8 }, var.alarms.thresholds)

  alarm_metrics = {
    spend = {
      metric_name         = "SMSMonthToDateSpentUSD"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      description         = "SMS of this month cost almost as much as monthly_spend_limit (${var.monthly_spend_limit} US dollars). At the limit AWS stops all SMS. Look who sends so many, then raise the limit if the messages are wanted."
    }

    success_rate = {
      metric_name         = "SMSSuccessRate"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      description         = "Too many SMS do not arrive. Look at providerResponse in the delivery logs, the rules of the country and the numbers that opted out."
    }
  }

  alarms = {
    for key, alarm in local.alarm_metrics : key => {
      description         = alarm.description
      namespace           = key == "spend" ? "AWS/SNS" : null
      metric_name         = key == "spend" ? alarm.metric_name : null
      statistic           = key == "spend" ? alarm.statistic : null
      comparison_operator = alarm.comparison_operator
      threshold           = local.thresholds[key]
      period              = key == "spend" ? 300 : null
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      metric_queries      = { for id in ["all"] : id => { expression = "SELECT AVG(${alarm.metric_name}) FROM \"AWS/SNS\"", label = alarm.metric_name, period = 300, return_data = true } if key == "success_rate" }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && contains(keys(local.thresholds), key)
  }
}
