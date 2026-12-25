locals {
  rendered_name     = "${var.application}-${var.environment}-${var.name}"
  cluster_name      = coalesce(var.cluster_name, local.rendered_name)
  description       = coalesce(var.description, "Cache ${local.cluster_name}")
  memcached         = var.engine == "memcached"
  joined            = !try(var.global.create, true)
  global_first      = try(var.global.create, false)
  sharded           = var.cluster_mode == "enabled"
  sharded_engine    = var.cluster_mode != "disabled"
  shards            = coalesce(var.shards, 1)
  replicas          = coalesce(var.replicas, 1)
  shards_managed    = var.auto_scaling.shards != null || local.global_first
  replicas_managed  = var.auto_scaling.replicas != null
  data_tiering      = can(regex("gd\\.", var.node_type))
  port              = coalesce(var.port, local.memcached ? 11211 : 6379)
  ip_discovery      = var.network_type == "ipv6" ? "ipv6" : "ipv4"
  create_user_group = length(var.users) > 0
  password_users    = { for label, user in var.users : label => user.password if user.password != null }
  log_types         = var.logs.create ? var.logs.types : toset([])

  memcached_settings = {
    nodes = coalesce(try(var.memcached.nodes, null), 2)
    tls   = coalesce(try(var.memcached.tls, null), true)
  }

  family = var.engine_version == null ? "" : {
    valkey    = "valkey${split(".", var.engine_version)[0]}"
    redis     = "redis${split(".", var.engine_version)[0]}"
    memcached = "memcached1.6"
  }[var.engine]

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  first_apply = terraform_data.created.output.at == plantimestamp()

  scaling = merge(
    { for label, scaling in { shards = var.auto_scaling.shards } : label => merge(scaling, {
      dimension = "NodeGroups"
      metric    = scaling.metric == "cpu" ? "ElastiCachePrimaryEngineCPUUtilization" : local.data_tiering ? "ElastiCacheDatabaseCapacityUsageCountedForEvictPercentage" : "ElastiCacheDatabaseMemoryUsageCountedForEvictPercentage"
    }) if scaling != null },
    { for label, scaling in { replicas = var.auto_scaling.replicas } : label => merge(scaling, {
      dimension = "Replicas"
      metric    = "ElastiCacheReplicaEngineCPUUtilization"
    }) if scaling != null },
  )

  scaling_schedules = merge([
    for key, scaling in local.scaling : { for label, item in scaling.schedules : "${key}/${label}" => merge(item, { scaling = key, label = label, limits = [scaling.min, scaling.max] }) }
  ]...)

  connect_policy_json = {
    for label, user in var.users : label => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToCache"
        Effect   = "Allow"
        Action   = ["elasticache:Connect"]
        Resource = [aws_elasticache_replication_group.this[0].arn, aws_elasticache_user.this[label].arn]
      }]
    }) if user.password == null
  }
}

locals {
  members = local.sharded ? flatten([
    for shard in range(1, local.shards + 1) : [for node in range(1, local.replicas + 2) : format("%04d-%03d", shard, node)]
  ]) : [for node in range(1, local.replicas + 2) : format("%03d", node)]

  small_node = can(regex("\\.(micro|small|medium|large)$", var.node_type))

  group_alarms = {
    engine_cpu = {
      metric    = "EngineCPUUtilization"
      statistic = "Maximum"
      default   = 90
      text      = "percent of the engine thread is in use. Look at the slow log, add replicas for reads or shards for writes, or use a larger node_type."
    }
    global_lag = {
      metric    = "GlobalDatastoreReplicationLag"
      statistic = "Maximum"
      default   = null
      text      = "seconds behind the first cluster of the global datastore. Look at the writes and the network of the first cluster."
    }
    memory = {
      metric    = local.data_tiering ? "DatabaseCapacityUsageCountedForEvictPercentage" : "DatabaseMemoryUsageCountedForEvictPercentage"
      statistic = "Maximum"
      default   = 80
      text      = "percent of the space is in use. When it is full, the cache removes items or refuses writes. Make the TTL shorter, add shards, or use a larger node_type."
    }
  }

  node_alarms = {
    login_failures = {
      metric    = "AuthenticationFailures"
      statistic = "Sum"
      default   = 0
      text      = "logins in a minute failed. Look at the token or password of the apps, and for somebody who tries passwords."
    }
    denied_commands = {
      metric    = "CommandAuthorizationFailures"
      statistic = "Sum"
      default   = null
      text      = "commands in a minute were refused, because the access_string of the user does not allow them."
    }
    connections = {
      metric    = "CurrConnections"
      statistic = "Maximum"
      default   = null
      text      = "clients are connected. Look for an app that opens a new connection for each request."
    }
    cpu = {
      metric    = "CPUUtilization"
      statistic = "Maximum"
      default   = local.small_node && !local.memcached ? 45 : 90
      text      = "percent CPU. Add nodes, or use a larger node_type."
    }
    durability_lag = {
      metric    = "DurabilityLag"
      statistic = "Maximum"
      default   = 5000
      text      = "milliseconds of writes are not in the log yet. At 10000 the cache refuses writes. Add shards."
    }
    evictions = {
      metric    = "Evictions"
      statistic = "Sum"
      default   = null
      text      = "items in a minute were pushed out, because the memory is full. Make the TTL shorter, add nodes or shards, or use a larger node_type."
    }
    denied_keys = {
      metric    = "KeyAuthorizationFailures"
      statistic = "Sum"
      default   = null
      text      = "requests in a minute were for keys that the access_string of the user does not allow."
    }
    replica_lag = {
      metric    = "ReplicationLag"
      statistic = "Maximum"
      default   = 30
      text      = "seconds behind the primary. Reads from this replica are old. Look at the writes, or use a larger node_type."
    }
    traffic = {
      metric    = "TrafficManagementActive"
      statistic = "Maximum"
      default   = 0
      text      = "(1 means yes): AWS slows down the requests, because the node is too small for them. Add shards or replicas, or use a larger node_type."
    }
  }

  alarm_defaults = {
    for key, alarm in merge(local.group_alarms, local.node_alarms) : key => alarm.default
    if alarm.default != null && (key != "durability_lag" || var.durability == "async") && (!local.memcached || key == "cpu")
  }

  thresholds = merge(local.alarm_defaults, var.alarms.thresholds)
  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarm_targets = merge(
    { for key, alarm in local.group_alarms : key => merge(alarm, { key = key, on = "cache ${local.cluster_name}", dimensions = { ReplicationGroupId = local.cluster_name } }) },
    { for key, alarm in local.node_alarms : key => merge(alarm, { key = key, on = "cache ${local.cluster_name}", dimensions = { CacheClusterId = local.cluster_name } }) if local.memcached },
    merge([for member in local.members : { for key, alarm in local.node_alarms : "${key}_${member}" => merge(alarm, { key = key, on = "node ${local.cluster_name}-${member}", dimensions = { CacheClusterId = "${local.cluster_name}-${member}" } }) } if !local.memcached]...),
  )

  alarms = {
    for label, alarm in local.alarm_targets : label => {
      description         = "ElastiCache ${alarm.on}: more than ${local.thresholds[alarm.key]} ${alarm.text}"
      comparison_operator = "GreaterThanThreshold"
      threshold           = local.thresholds[alarm.key]
      namespace           = "AWS/ElastiCache"
      metric_name         = alarm.metric
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
    } if contains(local.alarm_keys, alarm.key)
  }
}
