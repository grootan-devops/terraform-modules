locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # MemoryDB cluster, ACL and user names: 1 to 40 characters, lowercase, no "--", no trailing hyphen.
  # Longer names keep a 34-character prefix (trailing hyphens stripped), then "-" and a 5-character
  # MD5 of the full name.
  id = length(local.rendered_name) > 40 ? "${replace(substr(local.rendered_name, 0, 34), "/-+$/", "")}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  module_acl_name = length("${local.rendered_name}-acl") > 40 ? "${replace(substr("${local.rendered_name}-acl", 0, 34), "/-+$/", "")}-${substr(md5("${local.rendered_name}-acl"), 0, 5)}" : "${local.rendered_name}-acl"

  user_names = {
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

  port   = 6379
  family = "memorydb_valkey7"

  # AWS: data tiering must be set when using r6gd nodes, and only those nodes support it.
  data_tiering = startswith(var.cluster.node_type, "db.r6gd.")

  # AWS supported node types page (MemoryDB), sizes per family.
  node_type_sizes = {
    r7g  = ["large", "xlarge", "2xlarge", "4xlarge", "8xlarge", "12xlarge", "16xlarge"]
    r6g  = ["large", "xlarge", "2xlarge", "4xlarge", "8xlarge", "12xlarge", "16xlarge"]
    r6gd = ["xlarge", "2xlarge", "4xlarge", "8xlarge"]
    t4g  = ["small", "medium"]
  }

  # The existing ACL comes through its data source so its open-access check runs first.
  acl_name = var.access.acl_name != null ? one(data.aws_memorydb_acl.existing[*].name) : one(aws_memorydb_acl.this[*].name)

  connect_policy_json = length(var.access.users) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "MemoryDBConnect"
        Effect   = "Allow"
        Action   = ["memorydb:Connect"]
        Resource = concat([aws_memorydb_cluster.this.arn], [for key in sort(keys(aws_memorydb_user.this)) : aws_memorydb_user.this[key].arn])
      }
    ]
  })

  # Node names follow the configured topology: <cluster>-SSSS-NNN. Nodes added outside Terraform are
  # not alarmed until the next apply.
  node_suffixes = flatten([
    for shard in range(1, var.topology.shards + 1) : [
      for node in range(1, var.topology.replicas_per_shard + 2) : format("%04d-%03d", shard, node)
    ]
  ])

  # available = false keeps a kind valid in thresholds and disabled but creates no alarm; its keys are
  # valid in disabled only.
  alarm_kinds = {
    cpu_utilization = {
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      available           = true
      description         = "Host CPU is high. On nodes with 2 vCPUs (t4g) set the threshold to 90 divided by the core count. Check EngineCPUUtilization for expensive commands, then scale up or add shards."
    }
    engine_cpu_utilization = {
      metric_name         = "EngineCPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      available           = true
      description         = "The Valkey engine thread is saturated. Look for expensive commands and hot keys, then scale up or add shards."
    }
    database_memory_usage = {
      metric_name         = "DatabaseMemoryUsagePercentage"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 80
      available           = true
      description         = "Memory use is high and evictions or out-of-memory errors are near. Review TTLs and maxmemory-policy, or scale up or add shards."
    }
    freeable_memory = {
      metric_name         = "FreeableMemory"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      threshold           = 104857600
      available           = true
      description         = "Host free memory is below the threshold (bytes). Check memory use and snapshot activity, or scale up."
    }
    evictions = {
      metric_name         = "Evictions"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = null
      available           = true
      description         = "Keys are being evicted because memory is full. Review TTLs and maxmemory-policy, or scale up or add shards."
    }
    curr_connections = {
      metric_name         = "CurrConnections"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = null
      available           = true
      description         = "Client connections are high. Check clients for connection leaks and use connection pooling."
    }
    replication_lag = {
      metric_name         = "ReplicationLag"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 30
      available           = var.topology.replicas_per_shard >= 1
      description         = "A replica lags its primary (seconds); reads from it may be stale. Check write load and network on the primary."
    }
    max_replication_throughput = {
      metric_name         = "MaxReplicationThroughput"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 104857600
      available           = true
      description         = "Write bursts exceed 100 MB per second, where MemoryDB throttles write throughput and write latency rises. Spread writes or add shards."
    }
    primary_link_health = {
      metric_name         = "PrimaryLinkHealthStatus"
      statistic           = "Minimum"
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      available           = true
      description         = "The primary node is not in sync with the engine (PrimaryLinkHealthStatus 0). Watch for a failover and check the cluster events; contact AWS Support if it persists."
    }
    authentication_failures = {
      metric_name         = "AuthenticationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      available           = true
      description         = "Failed AUTH attempts. Check client IAM tokens and users, and look for unauthorized access attempts."
    }
    key_authorization_failures = {
      metric_name         = "KeyAuthorizationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      available           = true
      description         = "Users accessed keys their access string does not allow. Check the user's access string and the client."
    }
    command_authorization_failures = {
      metric_name         = "CommandAuthorizationFailures"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      available           = true
      description         = "Users ran commands their access string does not allow. Check the user's access string and the client."
    }
    # No multi-Region replication lag kind: AWS emits MultiRegionClusterReplicationLag per shard and
    # source/destination Region pair, not per node, and documents no dimension names for it.
  }

  # Every alarm key the configured topology can produce (<kind>_<shard>_<node>). alarms.disabled is
  # validated against these keys and the kinds.
  alarm_key_nodes = {
    for pair in setproduct(keys(local.alarm_kinds), local.node_suffixes) :
    "${pair[0]}_${replace(pair[1], "-", "_")}" => { kind = pair[0], node = pair[1] }
  }

  # Alarm keys whose kind applies to the configured topology. Key entries in alarms.thresholds are
  # validated against these, so a key threshold never silently does nothing. A kind threshold whose
  # kind does not apply (replication_lag with no replicas) is accepted and does nothing.
  alarm_keys_available = [for key, alarm in local.alarm_key_nodes : key if local.alarm_kinds[alarm.kind].available]

  # A threshold set for the key wins over one set for its kind, which wins over the default.
  alarm_thresholds = {
    for key, alarm in local.alarm_key_nodes :
    key => lookup(var.alarms.thresholds, key, lookup(var.alarms.thresholds, alarm.kind, local.alarm_kinds[alarm.kind].threshold))
  }

  # O10: AWS shows the dimensions in one example only (ClusterName=mycluster,NodeId=0002 on
  # cloudwatchmetrics.html) and does not document the node value form. The module uses the node name;
  # the sandbox run and a CloudWatch console check confirm both before release.
  alarms = !var.alarms.create ? {} : {
    for key, alarm in local.alarm_key_nodes : key => {
      description         = "${local.alarm_kinds[alarm.kind].description} Node ${local.id}-${alarm.node}."
      namespace           = "AWS/MemoryDB"
      metric_name         = local.alarm_kinds[alarm.kind].metric_name
      dimensions          = { ClusterName = local.id, NodeId = "${local.id}-${alarm.node}" }
      statistic           = local.alarm_kinds[alarm.kind].statistic
      comparison_operator = local.alarm_kinds[alarm.kind].comparison_operator
      threshold           = local.alarm_thresholds[key]
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
    } if local.alarm_kinds[alarm.kind].available && local.alarm_thresholds[key] != null && !contains(var.alarms.disabled, alarm.kind) && !contains(var.alarms.disabled, key)
  }
}
