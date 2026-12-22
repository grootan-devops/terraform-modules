locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # ElastiCache replication group and user IDs: 1 to 40 characters, no trailing hyphen. Longer names keep
  # a 34-character prefix (trailing hyphens stripped), then "-" and a 5-character MD5 of the full name.
  id = length(local.rendered_name) > 40 ? "${replace(substr(local.rendered_name, 0, 34), "/-+$/", "")}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  user_ids = {
    for key in keys(var.access.users) : key => (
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

  port                 = 6379
  family               = "valkey${split(".", var.engine_version)[0]}"
  cluster_mode_enabled = var.topology.cluster_mode == "enabled"
  data_tiering         = endswith(split(".", var.node_type)[1], "gd")

  parameters = merge(var.parameters, { "cluster-enabled" = local.cluster_mode_enabled ? "yes" : "no" })

  user_group_id = var.access.user_group_id != null ? var.access.user_group_id : one(aws_elasticache_user_group.this[*].user_group_id)

  iam_user_keys = sort([for key, user in var.access.users : key if user.authentication == "iam"])

  connect_policy_json = length(local.iam_user_keys) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ElastiCacheConnect"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = concat([aws_elasticache_replication_group.this.arn], [for key in local.iam_user_keys : aws_elasticache_user.this[key].arn])
      }
    ]
  })

  log_types = { for key, log_type in { slow_log = "slow-log", engine_log = "engine-log" } : key => log_type if var.logging[key] }

  # ElastiCache delivers logs through delivery.logs.amazonaws.com (CloudWatch Logs V1 permissions).
  log_producers = {
    delivery = {
      service         = "delivery.logs.amazonaws.com"
      source_accounts = [data.aws_caller_identity.current.account_id]
      source_arns     = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:*"]
    }
  }

  # Member cluster IDs follow the configured topology: <id>-NNN (cluster mode disabled) or
  # <id>-SSSS-NNN (enabled). Nodes added outside Terraform are not alarmed until the next apply.
  node_suffixes = local.cluster_mode_enabled ? flatten([
    for shard in range(1, var.topology.shards + 1) : [
      for node in range(1, var.topology.replicas_per_shard + 2) : format("%04d-%03d", shard, node)
    ]
  ]) : [for node in range(1, var.topology.replicas_per_shard + 2) : format("%03d", node)]

  alarm_kinds = {
    cpu_utilization = {
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      description         = "Host CPU is high. On nodes with 2 vCPUs or fewer set a lower threshold (90 divided by the core count). Check EngineCPUUtilization and the slow log, then scale up or out."
    }
    engine_cpu_utilization = {
      metric_name         = "EngineCPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      description         = "The Valkey engine thread is saturated. Check the slow log for expensive commands, spread hot keys, or scale up or add shards."
    }
    database_memory_usage = {
      metric_name         = "DatabaseMemoryUsagePercentage"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 80
      description         = "Memory use is high and evictions are near. Review TTLs and maxmemory-policy, or scale up or add shards."
    }
    freeable_memory = {
      metric_name         = "FreeableMemory"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      threshold           = 104857600
      description         = "Host free memory is low (bytes). Check reserved-memory-percent and snapshot activity, or scale up."
    }
    evictions = {
      metric_name         = "Evictions"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = null
      description         = "Keys are being evicted because memory is full. Review TTLs and maxmemory-policy, or scale up or add shards."
    }
    curr_connections = {
      metric_name         = "CurrConnections"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = null
      description         = "Client connections are high. Check for connection leaks and use connection pooling in clients."
    }
    replication_lag = {
      metric_name         = "ReplicationLag"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 30
      description         = "A replica lags the primary (seconds). Check write load and network on the primary; reads from this replica may be stale."
    }
    traffic_management_active = {
      metric_name         = "TrafficManagementActive"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "ElastiCache is throttling traffic because the node is under-scaled. Scale up or add shards or replicas."
    }
    authentication_failures = {
      metric_name         = "AuthenticationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "Failed AUTH attempts. Check client credentials and IAM tokens, and look for unauthorized access attempts."
    }
    key_authorization_failures = {
      metric_name         = "KeyAuthorizationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "Users accessed keys their access string does not allow. Check the user's access string and the client."
    }
    command_authorization_failures = {
      metric_name         = "CommandAuthorizationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "Users ran commands their access string does not allow. Check the user's access string and the client."
    }
  }

  # Every alarm key the configured topology can produce (<kind>_<node suffix>). alarms.disabled and
  # alarms.thresholds are validated against these keys and the kinds.
  alarm_key_nodes = {
    for pair in setproduct(keys(local.alarm_kinds), local.node_suffixes) :
    "${pair[0]}_${replace(pair[1], "-", "_")}" => { kind = pair[0], node = pair[1] }
  }

  # A threshold set for the key wins over one set for its kind, which wins over the default.
  alarm_thresholds = {
    for key, alarm in local.alarm_key_nodes :
    key => lookup(var.alarms.thresholds, key, lookup(var.alarms.thresholds, alarm.kind, local.alarm_kinds[alarm.kind].threshold))
  }

  # disabled skips a whole kind or a single key.
  alarms = !var.alarms.create ? {} : {
    for key, alarm in local.alarm_key_nodes : key => {
      description         = "${local.alarm_kinds[alarm.kind].description} Node ${local.id}-${alarm.node}."
      namespace           = "AWS/ElastiCache"
      metric_name         = local.alarm_kinds[alarm.kind].metric_name
      dimensions          = { CacheClusterId = "${local.id}-${alarm.node}", CacheNodeId = "0001" }
      statistic           = local.alarm_kinds[alarm.kind].statistic
      comparison_operator = local.alarm_kinds[alarm.kind].comparison_operator
      threshold           = local.alarm_thresholds[key]
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
    } if local.alarm_thresholds[key] != null && !contains(var.alarms.disabled, alarm.kind) && !contains(var.alarms.disabled, key)
  }
}
