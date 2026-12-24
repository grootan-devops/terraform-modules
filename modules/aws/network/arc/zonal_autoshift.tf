resource "aws_arczonalshift_zonal_autoshift_configuration" "this" {
  for_each = var.zonal_autoshift

  resource_arn           = each.value.resource_arn
  zonal_autoshift_status = each.value.enabled ? "ENABLED" : "DISABLED"
  allowed_windows        = length(each.value.allowed_windows) > 0 ? each.value.allowed_windows : null
  blocked_windows        = length(each.value.blocked_windows) > 0 ? each.value.blocked_windows : null
  blocked_dates          = length(each.value.blocked_dates) > 0 ? each.value.blocked_dates : null

  dynamic "outcome_alarms" {
    for_each = each.value.outcome_alarm_arns

    content {
      alarm_identifier = outcome_alarms.value
      type             = "CLOUDWATCH"
    }
  }

  dynamic "blocking_alarms" {
    for_each = each.value.blocking_alarm_arns

    content {
      alarm_identifier = blocking_alarms.value
      type             = "CLOUDWATCH"
    }
  }
}

resource "aws_arczonalshift_autoshift_observer_notification_status" "this" {
  count = var.autoshift_notifications == null ? 0 : 1

  status = var.autoshift_notifications ? "ENABLED" : "DISABLED"
}
