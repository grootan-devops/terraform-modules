locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  endpoint_groups = merge({}, [
    for listener_key, listener in var.listeners : {
      for group_key, group in listener.endpoint_groups : "${listener_key}_${group_key}" => merge(group, {
        listener_key = listener_key
        group_key    = group_key
        first_port   = try(listener.port_ranges[0].from_port, null)
      })
    }
  ]...)

  alarm_kinds = {
    no_healthy_endpoints = {
      metric_name         = "HealthyEndpointCount"
      statistic           = "Minimum"
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      action              = "has too few healthy endpoints. Global Accelerator sends the traffic to another Region, or to all endpoints when none is healthy. Check the targets and the health checks."
    }
    unhealthy_endpoints = {
      metric_name         = "UnhealthyEndpointCount"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      action              = "has unhealthy endpoints. Check the targets, the health checks and the security groups of the endpoints."
    }
  }

  alarm_entries = merge({}, [
    for group_key, group in local.endpoint_groups : {
      for kind, alarm in local.alarm_kinds : "${group_key}_${kind}" => merge(alarm, {
        listener_key = group.listener_key
        group_key    = group_key
        region       = group.region
        description  = "Endpoint group ${group.group_key} of listener ${group.listener_key} in ${group.region} ${alarm.action}"
      })
    } if length(group.endpoints) > 0
  ]...)

  alarm_keys = sort(keys(local.alarm_entries))

  alarms = {
    for key, alarm in local.alarm_entries : key => alarm if var.alarms.create && !contains(var.alarms.disabled, key)
  }

  alarm_actions = var.alarms.sns_topic_arn == null ? [] : [var.alarms.sns_topic_arn]

  flow_logs_prefix = try(var.flow_logs.s3_prefix, "")

  flow_logs_statements = {
    AcceleratorFlowLogsWrite = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/${local.flow_logs_prefix}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] },
        { test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] },
      ]
    }
    AcceleratorFlowLogsAclCheck = {
      actions           = ["s3:GetBucketAcl"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["delivery.logs.amazonaws.com"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [data.aws_caller_identity.current.account_id] },
      ]
    }
  }
}
