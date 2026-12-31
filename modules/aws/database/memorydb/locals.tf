locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  cluster_name  = coalesce(var.cluster_name, local.rendered_name)
  description   = coalesce(var.description, "MemoryDB cluster ${local.cluster_name}")
  kind          = var.global == null ? "single" : var.global.create ? "first" : "joined"
  global_id     = local.kind == "first" ? aws_memorydb_multi_region_cluster.this[0].multi_region_cluster_name : try(var.global.id, null)
  cluster       = one(concat(aws_memorydb_cluster.this, aws_memorydb_cluster.member))

  ip_discovery         = var.network_type == "ipv6" ? "ipv6" : "ipv4"
  data_tiering         = startswith(var.node_type, "db.r6gd.")
  search               = lookup(var.parameters, "search-enabled", "no") == "yes"
  small_node           = can(regex("^db\\.(t4g\\.|r[67]g\\.large$)", var.node_type))
  parameter_group_name = length(var.parameters) > 0 ? aws_memorydb_parameter_group.this[0].name : "default.memorydb-${var.engine}7"
  final_snapshot_name  = var.final_snapshot ? "${local.cluster_name}-final-${substr(terraform_data.created.id, 0, 8)}" : null

  acl_name   = var.open_access ? "open-access" : aws_memorydb_acl.this.name
  user_names = { for label in keys(var.users) : label => "${local.cluster_name}-${label}" }

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  connect_policies = {
    for label, user in aws_memorydb_user.this : label => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = "ConnectToMemoryDB"
        Effect   = "Allow"
        Action   = "memorydb:Connect"
        Resource = [local.cluster.arn, user.arn]
      }]
    })
  }

  alert_patterns = {
    deleted = [{ eventName = ["DeleteCluster"], requestParameters = { clusterName = [local.cluster_name] } }]
    changed = [{ eventName = ["UpdateCluster"], requestParameters = { clusterName = [local.cluster_name] } }]
    access_changed = concat(
      [{ eventName = ["DeleteACL", "UpdateACL"], requestParameters = { aCLName = [local.cluster_name] } }],
      [for names in [sort(setunion(values(local.user_names), var.existing_users))] : { eventName = ["DeleteUser", "UpdateUser"], requestParameters = { userName = names } } if length(names) > 0],
    )
  }
}

locals {
  metric_alarms = {
    connections = {
      metric  = "CurrConnections"
      default = null
      text    = "clients are connected to one node. Look for an app that opens a new connection for each request."
    }
    cpu = {
      metric  = "CPUUtilization"
      default = local.small_node ? 45 : null
      missing = "missing"
      text    = "percent CPU on the busiest node. Add replicas for reads, add shards for writes, or use a larger node_type."
    }
    denied_commands = {
      metric  = "CommandAuthorizationFailures"
      default = 0
      periods = 1
      text    = "commands in a minute were refused, because the access_string of the user does not allow them. Look at ACL LOG in the cluster."
    }
    denied_keys = {
      metric  = "KeyAuthorizationFailures"
      default = 0
      periods = 1
      text    = "requests in a minute were refused, because the access_string of the user does not allow the key. Look at ACL LOG in the cluster."
    }
    engine_cpu = {
      metric  = "EngineCPUUtilization"
      default = 90
      missing = "missing"
      text    = "percent of the engine core is in use on the busiest node. Look for slow commands and hot keys, then add shards."
    }
    evictions = {
      metric  = "Evictions"
      default = null
      text    = "keys in a minute were removed on one node, because the memory is full. Add shards or use a larger node_type."
    }
    global_lag = {
      metric  = "MultiRegionClusterReplicationLag"
      default = var.global == null ? null : 60000
      text    = "milliseconds pass until a write of another Region arrives, for one of the multi-Region clusters in this Region. If the Region has a problem, send your users to a healthy one."
    }
    login_failures = {
      metric  = "AuthenticationFailures"
      default = 0
      periods = 1
      text    = "logins in a minute failed. Look at the users, at the IAM rights of the apps, and for somebody who tries passwords."
    }
    memory = {
      metric  = "DatabaseCapacityUsagePercentage"
      default = 80
      missing = "missing"
      text    = "percent of the space for data is in use on the fullest node. At 100 percent AWS refuses writes. Add shards or use a larger node_type."
    }
    replica_lag = {
      metric  = "ReplicationLag"
      default = var.replicas > 0 ? 30 : null
      text    = "seconds is a replica behind its primary, so it answers with old data. Look at the number of writes."
    }
    write_throughput = {
      metric  = "MaxReplicationThroughput"
      default = 100000000
      text    = "bytes for each second are written at the peak in one shard. Above 100 MB for each second AWS slows down writes. Add shards."
    }
  }

  low_alarms = {
    free_memory = {
      metric  = "FreeableMemory"
      default = 100000000
      text    = "bytes of memory are free on one node. Use a larger node_type or add shards."
    }
  }

  thresholds = merge(
    { for key, alarm in merge(local.metric_alarms, local.low_alarms) : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = {
    for key, alarm in merge(local.metric_alarms, local.low_alarms) : key => {
      description         = "MemoryDB cluster ${local.cluster_name}: ${contains(keys(local.low_alarms), key) ? "less" : "more"} than ${local.thresholds[key]} ${alarm.text}"
      comparison_operator = contains(keys(local.low_alarms), key) ? "LessThanThreshold" : "GreaterThanThreshold"
      threshold           = local.thresholds[key]
      evaluation_periods  = lookup(alarm, "periods", 3)
      datapoints_to_alarm = lookup(alarm, "periods", 3)
      treat_missing_data  = lookup(alarm, "missing", "notBreaching")

      metric_queries = {
        worst_node = {
          expression  = "SELECT ${contains(keys(local.low_alarms), key) ? "MIN" : "MAX"}(${alarm.metric}) FROM \"AWS/MemoryDB\"${key == "global_lag" ? "" : " WHERE ClusterName = '${local.cluster_name}'"}"
          label       = alarm.metric
          period      = 300
          return_data = true
        }
      }
    } if contains(local.alarm_keys, key)
  }
}
