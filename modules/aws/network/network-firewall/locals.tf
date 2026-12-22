locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  policy_name   = "${local.rendered_name}-policy"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # Type and capacity force a new rule group. The hash puts them in the name so the replacement can be
  # created before the old group is detached from the policy and deleted (create_before_destroy).
  rule_group_names = {
    for k, g in var.rule_groups :
    k => "${local.rendered_name}-${k}-${substr(md5("${g.type}-${g.capacity}"), 0, 6)}"
  }

  stateless_rule_group_references = merge(
    {
      for k, g in var.rule_groups : "module-${k}" => {
        arn      = aws_networkfirewall_rule_group.this[k].arn
        priority = g.priority
      } if g.type == "STATELESS"
    },
    {
      for k, r in var.policy.stateless_rule_group_references : "reference-${k}" => {
        arn      = r.arn
        priority = r.priority
      }
    },
  )

  stateful_rule_group_references = merge(
    {
      for k, g in var.rule_groups : "module-${k}" => {
        arn             = aws_networkfirewall_rule_group.this[k].arn
        priority        = g.priority
        override_action = null
      } if g.type == "STATEFUL"
    },
    {
      for k, r in var.policy.stateful_rule_group_references : "reference-${k}" => {
        arn             = r.arn
        priority        = r.priority
        override_action = r.override_action
      }
    },
  )

  cloudwatch_log_destinations = {
    for log_type, d in var.logging.destinations : log_type => d
    if var.logging.create && d.type == "CloudWatchLogs"
  }

  log_destinations = merge(
    { for log_type, lg in aws_cloudwatch_log_group.this : log_type => tomap({ logGroup = lg.name }) },
    {
      for log_type, d in var.logging.destinations : log_type => (
        d.prefix == null ? tomap({ bucketName = d.bucket_name }) : tomap({ bucketName = d.bucket_name, prefix = d.prefix })
      ) if d.type == "S3"
    },
    {
      for log_type, d in var.logging.destinations : log_type => tomap({ deliveryStream = d.delivery_stream_name })
      if d.type == "KinesisDataFirehose"
    },
  )

  alarm_defaults = {
    other_dropped_packets = {
      metric_name        = "OtherDroppedPackets"
      threshold          = 0
      evaluation_periods = 1
      description        = "Network Firewall dropped packets for reasons other than rules or packet validation, including throttling of bursting traffic. Check traffic per Availability Zone against the 100 Gbps per-AZ endpoint quota, spread load across AZs, and open an AWS Support case if drops continue."
    }
    invalid_dropped_packets = {
      metric_name        = "InvalidDroppedPackets"
      threshold          = 100
      evaluation_periods = 3
      description        = "Network Firewall dropped packets that failed packet validation for 15 minutes. Inspect the flow logs for the source, check for asymmetric routing through the firewall endpoints (every AZ must route both directions through its own endpoint), and fix the routes or the sending client."
    }
    stream_exception_policy_packets = {
      metric_name        = "StreamExceptionPolicyPackets"
      threshold          = 100
      evaluation_periods = 3
      description        = "Packets hit the stream exception policy (traffic broken midstream) for 15 minutes. Check for asymmetric routing, endpoint or AZ failover, or long-idle TCP flows above the policy tcp_idle_timeout_seconds, and fix routes or raise the timeout."
    }
  }

  alarms = {
    for key, a in local.alarm_defaults : key => merge(a, {
      threshold = lookup(var.alarms.thresholds, key, a.threshold)
    })
    if var.alarms.create && !contains(var.alarms.disabled, key)
  }

  alarm_actions = var.alarms.sns_topic_arn == null ? [] : [var.alarms.sns_topic_arn]
}
