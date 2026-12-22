locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Serverless cache and user IDs: at most 40 characters, no trailing hyphen. Longer names keep a
  # 34-character prefix (trailing hyphens stripped), then "-" and a 5-character MD5 of the full name.
  id = length(local.rendered_name) > 40 ? "${replace(substr(local.rendered_name, 0, 34), "/-+$/", "")}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  users = try(var.access.users, {})

  user_ids = {
    for key in keys(local.users) : key => (
      length("${local.rendered_name}-${key}") > 40
      ? "${replace(substr("${local.rendered_name}-${key}", 0, 34), "/-+$/", "")}-${substr(md5("${local.rendered_name}-${key}"), 0, 5)}"
      : "${local.rendered_name}-${key}"
    )
  }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  major_engine_version = coalesce(var.major_engine_version, var.engine == "memcached" ? "1.6" : "8")

  # AWS requires both ports to be open to clients; the second one serves reads from the nearest AZ.
  ports = var.engine == "memcached" ? { primary = 11211, reader = 11212 } : { primary = 6379, reader = 6380 }

  # Keys come from the caller's map labels, so they are known at plan.
  ingress = merge(
    { for pair in setproduct(keys(var.network.ingress_security_group_ids), keys(local.ports)) : "sg-${pair[0]}-${pair[1]}" => { label = pair[0], port = local.ports[pair[1]], security_group_id = var.network.ingress_security_group_ids[pair[0]], cidr_ipv4 = null } },
    { for pair in setproduct(keys(var.network.ingress_cidr_ipv4), keys(local.ports)) : "cidr-${pair[0]}-${pair[1]}" => { label = pair[0], port = local.ports[pair[1]], security_group_id = null, cidr_ipv4 = var.network.ingress_cidr_ipv4[pair[0]] } },
  )

  data_storage_limited = var.usage_limits.data_storage_gb.minimum != null || var.usage_limits.data_storage_gb.maximum != null
  ecpu_limited         = var.usage_limits.ecpu_per_second.minimum != null || var.usage_limits.ecpu_per_second.maximum != null

  user_group_id = length(local.users) > 0 ? one(aws_elasticache_user_group.this[*].user_group_id) : try(var.access.user_group_id, null)

  connect_policy_json = length(local.users) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ElastiCacheConnect"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = concat([aws_elasticache_serverless_cache.this.arn], [for key in sort(keys(local.users)) : aws_elasticache_user.this[key].arn])
      }
    ]
  })

  # A null threshold means the alarm exists only when the caller sets alarms.thresholds for it.
  alarm_catalogue = {
    throttled_cmds = {
      metric_name = "ThrottledCmds"
      statistic   = "Sum"
      threshold   = 1
      description = "ElastiCache throttled requests: load grew faster than the cache can scale, or reached usage_limits.ecpu_per_second.maximum. Raise the maximum, or set a minimum before a known peak."
    }
    bytes_used = {
      metric_name = "BytesUsedForCache"
      statistic   = "Maximum"
      threshold   = var.usage_limits.data_storage_gb.maximum == null ? null : floor(var.usage_limits.data_storage_gb.maximum * 1073741824 * 0.8)
      description = "Stored data (bytes) nears usage_limits.data_storage_gb.maximum, where ElastiCache starts evicting keys. Review TTLs or raise the maximum."
    }
    ecpu = {
      metric_name = "ElastiCacheProcessingUnits"
      statistic   = "Sum"
      threshold   = var.usage_limits.ecpu_per_second.maximum == null ? null : floor(var.usage_limits.ecpu_per_second.maximum * 60 * 0.8)
      description = "ECPUs per minute near usage_limits.ecpu_per_second.maximum, where ElastiCache starts throttling. Look for expensive commands and large values, or raise the maximum."
    }
    evictions = {
      metric_name = "Evictions"
      statistic   = "Sum"
      threshold   = null
      description = "Keys are being evicted because the cache is at its storage limit. Review TTLs or raise usage_limits.data_storage_gb.maximum."
    }
    curr_connections = {
      metric_name = "CurrConnections"
      statistic   = "Maximum"
      threshold   = null
      description = "Client connections are high. Check for connection leaks and use connection pooling in clients."
    }
    read_latency = {
      metric_name = "SuccessfulReadRequestLatency"
      statistic   = "Average"
      threshold   = null
      description = "Read latency (microseconds) is high. Check for large values, expensive commands and throttling."
    }
    write_latency = {
      metric_name = "SuccessfulWriteRequestLatency"
      statistic   = "Average"
      threshold   = null
      description = "Write latency (microseconds) is high. Check for large values, expensive commands and throttling."
    }
  }

  alarm_thresholds = { for key, alarm in local.alarm_catalogue : key => lookup(var.alarms.thresholds, key, alarm.threshold) }

  alarms = {
    for key, alarm in local.alarm_catalogue : key => {
      description         = "${alarm.description} Cache ${local.id}."
      namespace           = "AWS/ElastiCache"
      metric_name         = alarm.metric_name
      dimensions          = { clusterId = local.id }
      statistic           = alarm.statistic
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_thresholds[key]
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && local.alarm_thresholds[key] != null && !contains(var.alarms.disabled, key)
  }
}
