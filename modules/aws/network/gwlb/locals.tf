locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Standard 12: aws_lb names are 1 to 32 characters; longer names keep a readable prefix and a hash.
  lb_name_hash = substr(md5(local.rendered_name), 0, 4)
  lb_name      = length(local.rendered_name) > 32 ? "${substr(local.rendered_name, 0, 27)}-${local.lb_name_hash}" : local.rendered_name

  # Target group names are always hashed, and the hash covers the ForceNew inputs target_type and
  # vpc_id. A replacement therefore gets a new name, so create_before_destroy does not collide with
  # the old group (names are unique per Region). Underscores in keys become hyphens.
  target_group_names = {
    for key, tg in var.target_groups : key => format(
      "%s-%s",
      substr("${local.rendered_name}-${replace(key, "_", "-")}", 0, 27),
      substr(md5("${local.rendered_name}-${key}-${tg.target_type}-${var.network.vpc_id}"), 0, 4),
    )
  }

  # IPv4 ranges an ip target address may fall in: RFC 1918, RFC 6598 and every associated IPv4 CIDR
  # block of the VPC (the primary block plus secondary associations).
  ip_target_cidrs = distinct(concat(
    ["10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10"],
    [data.aws_vpc.this.cidr_block],
    [for association in data.aws_vpc.this.cidr_block_associations : association.cidr_block if association.state == "associated"],
  ))

  # path and matcher are sent only with HTTP or HTTPS, defaulting to the AWS values "/" and "200-399".
  health_checks = {
    for key, tg in var.target_groups : key => merge(tg.health_check, {
      path    = contains(["HTTP", "HTTPS"], tg.health_check.protocol) ? coalesce(tg.health_check.path, "/") : null
      matcher = contains(["HTTP", "HTTPS"], tg.health_check.protocol) ? coalesce(tg.health_check.matcher, "200-399") : null
    })
  }

  lb_alarm_keys = ["rejected_flows", "packets_dropped_invalid_geneve_tunnel", "packets_dropped_invalid_endpoint_id", "packets_dropped_invalid_flow_cookie"]
  alarm_keys    = concat(local.lb_alarm_keys, flatten([for key in keys(var.target_groups) : ["unhealthy_hosts__${key}", "healthy_hosts__${key}"]]))

  lb_alarm_definitions = {
    rejected_flows = {
      description         = "The GWLB rejected new flows, usually because no healthy target or capacity was available. Check target health and appliance capacity, then the GWLB quotas."
      metric_name         = "RejectedFlowCount"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      period              = 60
      evaluation_periods  = 3
    }
    packets_dropped_invalid_geneve_tunnel = {
      description         = "The GWLB dropped packets returned by an appliance with an invalid GENEVE tunnel. Check the appliance GENEVE handling (UDP 6081, header returned unchanged) and its MTU (at least 8568)."
      metric_name         = "PacketsDroppedCount_InvalidGeneveTunnel"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      period              = 300
      evaluation_periods  = 1
    }
    packets_dropped_invalid_endpoint_id = {
      description         = "The GWLB dropped packets with an invalid GWLB endpoint ID in the GENEVE header. Check that appliances return the GENEVE options unchanged."
      metric_name         = "PacketsDroppedCount_InvalidGwlbEndpointId"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      period              = 300
      evaluation_periods  = 1
    }
    packets_dropped_invalid_flow_cookie = {
      description         = "The GWLB dropped packets with an invalid flow cookie in the GENEVE header. Check that appliances return the GENEVE options unchanged."
      metric_name         = "PacketsDroppedCount_InvalidGwlbFlowCookie"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      period              = 300
      evaluation_periods  = 1
    }
  }

  target_group_alarm_definitions = merge([
    for key, tg in aws_lb_target_group.this : {
      "unhealthy_hosts__${key}" = {
        description         = "Target group ${key} has unhealthy appliances. Existing flows stay on a failed target unless target_failover is rebalance. Check the appliance health check port and the appliance logs."
        metric_name         = "UnHealthyHostCount"
        statistic           = "Maximum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        period              = 60
        evaluation_periods  = 3
        target_group        = tg.arn_suffix
      }
      "healthy_hosts__${key}" = {
        description         = "Target group ${key} has no healthy appliance, so the GWLB drops the traffic it inspects. Restore at least one healthy target in every enabled Availability Zone now."
        metric_name         = "HealthyHostCount"
        statistic           = "Minimum"
        comparison_operator = "LessThanThreshold"
        threshold           = 1
        period              = 60
        evaluation_periods  = 3
        target_group        = tg.arn_suffix
      }
    }
  ]...)

  alarms = var.alarms.create ? {
    for key, alarm in merge(
      { for key, alarm in local.lb_alarm_definitions : key => merge(alarm, { target_group = null }) },
      local.target_group_alarm_definitions,
      ) : key => {
      description         = alarm.description
      namespace           = "AWS/GatewayELB"
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = alarm.period
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.evaluation_periods
      treat_missing_data  = "notBreaching"
      dimensions = alarm.target_group == null ? { LoadBalancer = aws_lb.this.arn_suffix } : {
        LoadBalancer = aws_lb.this.arn_suffix
        TargetGroup  = alarm.target_group
      }
    } if !contains(var.alarms.disabled, key)
  } : {}
}
