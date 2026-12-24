locals {
  rendered_name     = "${var.application}-${var.environment}-${var.name}"
  cluster_name      = coalesce(var.cluster_name, local.rendered_name)
  cache_arn         = "arn:${data.aws_partition.current.partition}:elasticache:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:serverlesscache:${local.cluster_name}"
  has_users         = var.engine != "memcached"
  create_user_group = length(var.users) > 0
  password_users    = { for label, user in var.users : label => user.password if user.password != null }
  ports             = local.has_users ? { primary = 6379, reader = 6380 } : { primary = 11211, reader = 11212 }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  connect_policy_json = {
    for label, user in var.users : label => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToCache"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = [aws_elasticache_serverless_cache.this.arn, aws_elasticache_user.this[label].arn]
      }]
    }) if user.password == null
  }

  alert_events = {
    changed         = ["Cache created", "Cache updated", "Snapshot created"]
    deleted         = ["Cache deleted"]
    failed          = ["Cache creation failed", "Cache update failed", "Cache updated failed"]
    limit_near      = ["Cache limit approaching"]
    snapshot_failed = ["Snapshot creation failed"]
  }

  max_storage_gb = try(var.usage_limits.storage_gb.max, null)
  max_ecpu       = try(var.usage_limits.ecpu_per_second.max, null)

  common_alarms = {
    connections = {
      metric    = "CurrConnections"
      statistic = "Maximum"
      default   = null
      text      = "clients are connected. Look for an app that opens a new connection for each request."
    }
    ecpu = {
      metric    = "ElastiCacheProcessingUnits"
      statistic = "Sum"
      default   = local.max_ecpu == null ? null : local.max_ecpu * 0.75
      factor    = 60
      text      = "ECPU per second are in use. At usage_limits.ecpu_per_second.max AWS slows the cache down. Look for expensive commands, or raise the limit."
    }
    evictions = {
      metric    = "Evictions"
      statistic = "Sum"
      default   = null
      text      = "items in a minute were pushed out, because the cache is full. Make the TTL shorter, or raise usage_limits.storage_gb.max."
    }
    read_latency = {
      metric    = "SuccessfulReadRequestLatency"
      statistic = "Average"
      default   = null
      text      = "microseconds for a read. Look for large values and expensive commands."
    }
    storage = {
      metric    = "BytesUsedForCache"
      statistic = "Maximum"
      default   = local.max_storage_gb == null ? null : local.max_storage_gb * 0.75
      factor    = 1000000000
      text      = "GB are stored. At usage_limits.storage_gb.max AWS removes items or refuses writes. Make the TTL shorter, or raise the limit."
    }
    throttled = {
      metric    = "ThrottledCmds"
      statistic = "Sum"
      default   = 0
      text      = "requests in a minute were slowed down: the traffic grew faster than the cache, or reached the limit. Set usage_limits.ecpu_per_second.min before a known peak."
    }
    write_latency = {
      metric    = "SuccessfulWriteRequestLatency"
      statistic = "Average"
      default   = null
      text      = "microseconds for a write. Look for large values and expensive commands."
    }
  }

  user_alarms = {
    login_failures = {
      metric    = "AuthenticationFailures"
      statistic = "Sum"
      default   = 0
      text      = "logins in a minute failed. Look at the token or password of the apps, and for somebody who tries passwords."
    }
    denied_commands = {
      metric    = "CommandAuthorizationFailures"
      statistic = "Sum"
      default   = 0
      text      = "commands in a minute were refused, because the access_string of the user does not allow them."
    }
    iam_throttled = {
      metric    = "IamAuthenticationThrottling"
      statistic = "Sum"
      default   = 0
      text      = "IAM logins in a minute were slowed down. Let the apps keep their connections open."
    }
    denied_keys = {
      metric    = "KeyAuthorizationFailures"
      statistic = "Sum"
      default   = 0
      text      = "requests in a minute were for keys that the access_string of the user does not allow."
    }
  }

  metric_alarms = merge(local.common_alarms, { for key, alarm in local.user_alarms : key => alarm if local.has_users })
  thresholds = merge(
    { for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )
  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = merge(
    {
      for key, alarm in local.metric_alarms : key => {
        description         = "Cache ${local.cluster_name}: more than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key] * lookup(alarm, "factor", 1)
        namespace           = "AWS/ElastiCache"
        metric_name         = alarm.metric
        dimensions          = { clusterId = local.cluster_name }
        statistic           = alarm.statistic
        period              = 60
        evaluation_periods  = 5
        datapoints_to_alarm = 3
        treat_missing_data  = "notBreaching"
        metric_queries      = {}
      } if contains(local.alarm_keys, key)
    },
    {
      for key in ["hit_rate"] : key => {
        description         = "Cache ${local.cluster_name}: less than ${local.thresholds[key]} percent of the reads find their key. Make the TTL longer, or check if these reads fit a cache."
        comparison_operator = "LessThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = null
        metric_name         = null
        dimensions          = {}
        statistic           = null
        period              = null
        evaluation_periods  = 3
        datapoints_to_alarm = 3
        treat_missing_data  = "notBreaching"

        metric_queries = {
          hit_rate = {
            expression  = "100 * hits / (hits + misses)"
            label       = "Reads that find their key, percent"
            return_data = true
            metric_name = null
            namespace   = null
            dimensions  = {}
            period      = null
            stat        = null
          }
          hits = {
            expression  = null
            label       = null
            return_data = false
            metric_name = local.has_users ? "CacheHits" : "GetHits"
            namespace   = "AWS/ElastiCache"
            dimensions  = { clusterId = local.cluster_name }
            period      = 300
            stat        = "Sum"
          }
          misses = {
            expression  = null
            label       = null
            return_data = false
            metric_name = local.has_users ? "CacheMisses" : "GetMisses"
            namespace   = "AWS/ElastiCache"
            dimensions  = { clusterId = local.cluster_name }
            period      = 300
            stat        = "Sum"
          }
        }
      } if contains(local.alarm_keys, key)
    },
  )
}
