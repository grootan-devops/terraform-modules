locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  keyspace_name = coalesce(var.keyspace_name, replace(local.rendered_name, "-", "_"))

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  simple_type         = "(ascii|bigint|blob|boolean|counter|date|decimal|double|float|inet|int|smallint|text|time|timestamp|timeuuid|tinyint|uuid|varint)"
  inner_type          = replace(local.simple_type, "counter|", "")
  own_column_type     = "(${join("|", concat([for type in keys(var.types) : type if !strcontains(type, "_")], ["-"]))})"
  column_type_pattern = "^(${local.simple_type}|(list|set)<${local.inner_type}>|map<${local.inner_type}, *${local.inner_type}>|${local.own_column_type}|frozen<${local.own_column_type}>)$"
  field_item          = "(${local.inner_type}|frozen<[a-z0-9_]+>)"
  field_collection    = "((list|set)<${local.field_item}>|map<${local.field_item}, *${local.field_item}>)"
  field_inner         = "(${local.field_item}|frozen<${local.field_collection}>)"
  field_nested        = "((list|set)<${local.field_inner}>|map<${local.field_item}, *${local.field_inner}>)"
  field_type_pattern  = "^(${local.field_item}|${local.field_nested}|frozen<${local.field_nested}>)$"
  outer_types         = [for name, fields in var.types : name if length(flatten([for type in values(fields) : regexall("frozen<([a-z0-9_]+)>", type)])) > 0]

  columns = { for name, table in var.tables : name => { for column, type in table.columns : column => replace(type, "/, */", ", ") } }

  scaling = merge([
    for name, table in var.tables : {
      for dimension in ["Read", "Write"] : "${name}/${lower(dimension)}" => merge(table.capacity[lower(dimension)], { table = name, dimension = dimension })
    } if table.capacity != null
  ]...)

  scaling_schedules = merge([
    for key, scaling in local.scaling : { for label, item in scaling.schedules : "${key}/${label}" => merge(item, { scaling = key, label = label, limits = [scaling.min, scaling.max] }) }
  ]...)

  arn_prefixes = {
    for region in setunion(var.replica_regions, [data.aws_region.current.region]) :
    region => "arn:${data.aws_partition.current.partition}:cassandra:${region}:${data.aws_caller_identity.current.account_id}:/keyspace"
  }

  table_arns = { for name, table in aws_keyspaces_table.this : name => table.arn }

  replica_table_arns = {
    for region in var.replica_regions : region => {
      for name, table in aws_keyspaces_table.this : name => "${local.arn_prefixes[region]}/${table.keyspace_name}/table/${name}"
    }
  }

  all_table_arns = concat(values(local.table_arns), flatten([for tables in values(local.replica_table_arns) : values(tables)]))

  access_actions = {
    reader = ["Select"]
    writer = ["Select", "Modify"]
  }

  access_policy_json = {
    for level, actions in local.access_actions : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          for arns in [local.all_table_arns] : {
            Sid      = "Tables"
            Effect   = "Allow"
            Action   = concat([for action in actions : "cassandra:${action}"], [for action in actions : "cassandra:${action}MultiRegionResource" if length(var.replica_regions) > 0])
            Resource = arns
          } if length(var.tables) > 0
        ],
        [{
          Sid      = "SystemTables"
          Effect   = "Allow"
          Action   = concat(["cassandra:Select"], length(var.replica_regions) > 0 ? ["cassandra:SelectMultiRegionResource"] : [])
          Resource = [for prefix in values(local.arn_prefixes) : "${prefix}/system*"]
        }],
        [
          for arn in [var.kms_key_arn] : {
            Sid       = "KeyThroughKeyspaces"
            Effect    = "Allow"
            Action    = ["kms:Decrypt"]
            Resource  = [arn]
            Condition = { StringLike = { "kms:ViaService" = "cassandra.*.${data.aws_partition.current.dns_suffix}" } }
          } if var.encryption == "customer_key"
        ],
      )
    })
  }

  alarm_catalog = {
    read_throttles = {
      metric      = "ReadThrottleEvents"
      threshold   = 10
      description = "Reads are refused because the table has no capacity left. With capacity: raise read.max. Without it: raise the load slowly, AWS needs up to 30 minutes for more than double the last peak."
    }

    write_throttles = {
      metric      = "WriteThrottleEvents"
      threshold   = 10
      description = "Writes are refused because the table has no capacity left. With capacity: raise write.max. Without it: raise the load slowly, AWS needs up to 30 minutes for more than double the last peak."
    }

    hot_partitions = {
      metric      = "StoragePartitionThroughputCapacityExceeded"
      threshold   = 10
      description = "One partition gets too many requests. AWS allows 3000 read and 1000 write units a second for each. Choose a partition key that spreads the load."
    }

    connection_limit = {
      metric      = "PerConnectionRequestRateExceeded"
      threshold   = 10
      description = "A client sends more than 3000 requests a second over one connection. Raise the number of connections in the driver."
    }

    system_errors = {
      metric      = "SystemErrors"
      threshold   = 5
      description = "Keyspaces has errors of its own. Clients should try again. If it does not stop, look at the AWS Health Dashboard."
    }

    user_errors = {
      metric      = "UserErrors"
      threshold   = 10
      description = "Clients send wrong requests. Look at the errors in the logs of the app: a wrong query, a missing table or a wrong signature."
    }

    read_units = {
      metric      = "ConsumedReadCapacityUnits"
      threshold   = null
      description = "The table reads more units a second than expected. Look for a full scan, and with capacity raise read.max before reads are refused."
    }

    write_units = {
      metric      = "ConsumedWriteCapacityUnits"
      threshold   = null
      description = "The table writes more units a second than expected. Look which app writes, and with capacity raise write.max before writes are refused."
    }

    replication_latency = {
      metric      = "ReplicationLatency"
      threshold   = 60000
      description = "Other Regions get the writes too late (in milliseconds). Look for refused requests there and at the AWS Health Dashboard."
    }
  }

  alarm_keys = concat(keys(local.alarm_catalog), flatten([for table in keys(var.tables) : [for key in keys(local.alarm_catalog) : "${table}_${key}"]]))

  possible_alarms = merge([
    for name, table in var.tables : {
      for key, alarm in local.alarm_catalog : "${name}_${key}" => {
        table       = name
        key         = key
        metric      = alarm.metric
        description = "${alarm.description} Table ${local.keyspace_name}.${name}."
        threshold = lookup(var.alarms.thresholds, "${name}_${key}", lookup(var.alarms.thresholds, key,
          endswith(key, "_units") && table.capacity != null ? try(max(table.capacity[trimsuffix(key, "_units")].max, values(table.capacity[trimsuffix(key, "_units")].schedules)[*].max...) * 0.9, null) : alarm.threshold
        ))
      } if key != "replication_latency" || length(var.replica_regions) > 0
    }
  ]...)

  alarms = {
    for name, alarm in local.possible_alarms : name => {
      description         = alarm.description
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = alarm.threshold
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"

      metric_queries = endswith(alarm.key, "_units") ? {
        used = {
          expression  = null
          label       = null
          period      = 300
          metric_name = alarm.metric
          namespace   = "AWS/Cassandra"
          dimensions  = { Keyspace = local.keyspace_name, TableName = alarm.table }
          stat        = "Sum"
          return_data = false
        }

        per_second = {
          expression  = "used / 300"
          label       = "${alarm.metric} a second"
          period      = null
          metric_name = null
          namespace   = null
          dimensions  = {}
          stat        = null
          return_data = true
        }
        } : {
        used = {
          expression  = alarm.key == "replication_latency" ? "SELECT MAX(${alarm.metric}) FROM \"AWS/Cassandra\" WHERE TableName = '${alarm.table}'" : "SELECT SUM(${alarm.metric}) FROM \"AWS/Cassandra\" WHERE Keyspace = '${local.keyspace_name}' AND TableName = '${alarm.table}'"
          label       = alarm.metric
          period      = 300
          metric_name = null
          namespace   = null
          dimensions  = {}
          stat        = null
          return_data = true
        }
      }
    } if var.alarms.create && alarm.threshold != null && length(setintersection(var.alarms.disabled, [name, alarm.key])) == 0
  }

  alert_patterns = {
    keyspace_changed = {
      eventName         = ["AlterKeyspace"]
      requestParameters = { keyspaceName = [local.keyspace_name] }
    }

    keyspace_deleted = {
      eventName         = ["DropKeyspace"]
      requestParameters = { keyspaceName = [local.keyspace_name] }
    }

    table_changed = {
      eventName         = ["AlterTable"]
      requestParameters = { keyspaceName = [local.keyspace_name], tableName = keys(var.tables) }
      userIdentity      = { invokedBy = [{ exists = false }, { "anything-but" = "application-autoscaling.amazonaws.com" }] }
    }

    table_deleted = {
      eventName         = ["DropTable"]
      requestParameters = { keyspaceName = [local.keyspace_name], tableName = keys(var.tables) }
    }
  }
}
