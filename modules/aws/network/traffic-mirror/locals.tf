locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  rules = merge({}, flatten([
    for filter_key, filter in var.filters : [
      for direction, rules in { ingress = filter.ingress_rules, egress = filter.egress_rules } : {
        for rule_key, rule in rules : "${filter_key}/${direction}/${rule_key}" => merge(rule, {
          filter_key = filter_key
          direction  = direction
        })
      }
    ]
  ])...)

  alarm_kinds = {
    skipped_in  = { metric_name = "NetworkSkipMirrorIn", direction = "incoming" }
    skipped_out = { metric_name = "NetworkSkipMirrorOut", direction = "outgoing" }
  }

  alarm_entries = merge({}, [
    for session_key, session in var.sessions : {
      for kind, alarm in local.alarm_kinds : "${session_key}_${kind}" => {
        description         = "Session ${session_key} misses ${alarm.direction} packets: the other traffic of the source instance comes first. Use a larger instance, a smaller packet_length or a narrower filter."
        namespace           = "AWS/EC2"
        metric_name         = alarm.metric_name
        dimensions          = { InstanceId = session.source_instance.id }
        statistic           = "Sum"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanThreshold"
        threshold           = 0
        treat_missing_data  = "notBreaching"
      }
    } if session.source_instance != null
  ]...)

  alarm_keys = sort(flatten([
    for session_key, session in var.sessions : [for kind in keys(local.alarm_kinds) : "${session_key}_${kind}"] if session.source_instance != null
  ]))

  alarms = {
    for key, alarm in local.alarm_entries : key => merge(alarm, {
      threshold = lookup(var.alarms.thresholds, key, alarm.threshold)
    }) if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
