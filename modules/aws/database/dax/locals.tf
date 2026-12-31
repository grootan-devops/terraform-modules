locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  cluster_name  = coalesce(var.cluster_name, local.rendered_name)
  region        = data.aws_region.current.region
  table_prefix  = "arn:${data.aws_partition.current.partition}:dynamodb:${local.region}:${data.aws_caller_identity.current.account_id}:table/"
  role_arn      = var.role == null ? module.role[0].arn : var.role.arn

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  table_actions = {
    read = [
      "dynamodb:BatchGetItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan",
    ]
    read_write = [
      "dynamodb:BatchGetItem", "dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:DescribeTable",
      "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:Query", "dynamodb:Scan", "dynamodb:UpdateItem",
    ]
  }

  table_arns     = { for access in keys(local.table_actions) : access => [for table in values(var.tables) : table.arn if table.access == access] }
  index_arns     = flatten([for table in values(var.tables) : [for index in table.indexes : "${table.arn}/index/${index}"]])
  table_key_arns = distinct([for table in values(var.tables) : table.kms_key_arn if table.kms_key_arn != null])

  role_statements = concat(
    [for access in keys(local.table_actions) : {
      Sid      = access == "read" ? "ReadTables" : "ReadAndWriteTables"
      Effect   = "Allow"
      Action   = local.table_actions[access]
      Resource = local.table_arns[access]
    } if length(local.table_arns[access]) > 0],
    [for resources in [local.index_arns] : {
      Sid      = "QueryIndexes"
      Effect   = "Allow"
      Action   = ["dynamodb:Query", "dynamodb:Scan"]
      Resource = resources
    } if length(resources) > 0],
    [for resources in [local.table_key_arns] : {
      Sid       = "DecryptTables"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = resources
      Condition = { StringEquals = { "kms:ViaService" = "dynamodb.${local.region}.${data.aws_partition.current.dns_suffix}" } }
    } if length(resources) > 0],
  )

  access_actions = {
    reader = ["dax:BatchGetItem", "dax:GetItem", "dax:Query", "dax:Scan"]
    writer = ["dax:BatchWriteItem", "dax:ConditionCheckItem", "dax:DeleteItem", "dax:PutItem", "dax:UpdateItem"]
  }

  access_policy_json = {
    for access, actions in local.access_actions : access => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid      = access == "reader" ? "ReadThroughDax" : "WriteThroughDax"
        Effect   = "Allow"
        Action   = actions
        Resource = aws_dax_cluster.this.arn
      }]
    })
  }

  metric_alarms = {
    connections = {
      metric    = "ClientConnections"
      statistic = "Maximum"
      default   = null
      text      = "clients are connected to one node. Look for an app that opens a new client for each request."
    }
    cpu = {
      metric    = "CPUUtilization"
      statistic = "Maximum"
      default   = 80
      missing   = "missing"
      text      = "percent CPU on the busiest node. Add nodes for more reads, or make a new cluster with a larger node_type for writes and cache misses."
    }
    errors = {
      metric    = "ErrorRequestCount"
      statistic = "Sum"
      default   = null
      text      = "requests in 5 minutes failed because of the caller, such as a missing right or throttling. Look at the logs of the apps."
    }
    evicted_bytes = {
      metric    = "EvictedSize"
      statistic = "Sum"
      default   = null
      text      = "bytes in 5 minutes left the cache early, because the memory is full. Make a new cluster with a larger node_type, or shorten the TTL."
    }
    faults = {
      metric    = "FaultRequestCount"
      statistic = "Sum"
      default   = 0
      period    = 60
      periods   = 1
      text      = "requests in a minute failed inside DAX. Look at the events of the cluster, and let the apps read from DynamoDB directly."
    }
    memory = {
      metric    = "CacheMemoryUtilization"
      statistic = "Maximum"
      default   = 90
      missing   = "missing"
      text      = "percent of the cache memory is in use on one node. At 100 percent DAX slows down writes. Make a new cluster with a larger node_type."
    }
    network_in = {
      metric    = "BaselineNetworkBytesInUtilization"
      statistic = "Maximum"
      default   = 80
      text      = "percent of the normal network limit for incoming data on one node. Add nodes or use a larger node_type."
    }
    network_out = {
      metric    = "BaselineNetworkBytesOutUtilization"
      statistic = "Maximum"
      default   = 80
      text      = "percent of the normal network limit for outgoing data on one node. Add nodes or use a larger node_type."
    }
    surplus_credits = {
      metric    = "CPUSurplusCreditsCharged"
      statistic = "Maximum"
      default   = startswith(var.node_type, "dax.t3.") ? 0 : null
      text      = "extra CPU credits cost money. The dax.t3 nodes are too small for this traffic: use dax.r7i."
    }
    throttled = {
      metric    = "ThrottledRequestCount"
      statistic = "Sum"
      default   = 0
      text      = "requests in 5 minutes were refused, because the cluster is too busy. Add nodes or use a larger node_type."
    }
  }

  thresholds = merge(
    { for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = merge(
    {
      for key, alarm in local.metric_alarms : key => {
        description         = "DAX cluster ${local.cluster_name}: more than ${local.thresholds[key]} ${alarm.text}"
        comparison_operator = "GreaterThanThreshold"
        threshold           = local.thresholds[key]
        namespace           = "AWS/DAX"
        metric_name         = alarm.metric
        dimensions          = { ClusterId = local.cluster_name }
        statistic           = alarm.statistic
        period              = lookup(alarm, "period", 300)
        evaluation_periods  = lookup(alarm, "periods", 3)
        datapoints_to_alarm = lookup(alarm, "periods", 3)
        treat_missing_data  = lookup(alarm, "missing", "notBreaching")
        metric_queries      = {}
      } if contains(local.alarm_keys, key)
    },
    {
      for key in ["hit_rate"] : key => {
        description         = "DAX cluster ${local.cluster_name}: less than ${local.thresholds[key]} percent of the reads come from the cache. Make the TTL longer, or check if these reads fit a cache."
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

        metric_queries = merge(
          {
            hit_rate = {
              expression  = "100 * (FILL(item_hits, 0) + FILL(query_hits, 0) + FILL(scan_hits, 0)) / (FILL(item_hits, 0) + FILL(query_hits, 0) + FILL(scan_hits, 0) + FILL(item_misses, 0) + FILL(query_misses, 0) + FILL(scan_misses, 0))"
              label       = "Reads from the cache, percent"
              return_data = true
              metric_name = null
              namespace   = null
              dimensions  = {}
              period      = null
              stat        = null
            }
          },
          {
            for id, metric in { item_hits = "ItemCacheHits", item_misses = "ItemCacheMisses", query_hits = "QueryCacheHits", query_misses = "QueryCacheMisses", scan_hits = "ScanCacheHits", scan_misses = "ScanCacheMisses" } : id => {
              expression                  = null
              label                       = null
              return_data                 = false
              metric_name                 = metric
              namespace                   = "AWS/DAX"
              dimensions                  = { ClusterId = local.cluster_name }
              period                      = 300
              stat                        = "Sum"
            }
          },
        )
      } if contains(local.alarm_keys, key)
    },
  )
}
