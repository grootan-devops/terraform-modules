locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  cluster_name  = coalesce(var.cluster_name, local.rendered_name)
  region        = data.aws_region.current.region

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  family = "neptune${join(".", slice(split(".", var.engine_version), 0, 2))}"

  instance_class_pattern = "^db\\.(serverless|t3\\.medium|t4g\\.medium|(r5|r5d|r6g|r6gd|r6i|r7g|r7i|r8g|x2g|x2gd|x2iedn|x2iezn)\\.([0-9]*x)?large)$"

  instance_classes = { for label, instance in var.instances : label => coalesce(instance.instance_class, var.instance_class) }
  zones            = distinct(data.aws_subnet.this[*].availability_zone)
  instance_zones   = { for index, label in keys(var.instances) : label => local.zones[index % length(local.zones)] }

  uses_serverless = contains(concat([var.instance_class], values(local.instance_classes)), "db.serverless")
  uses_burstable  = anytrue([for class in values(local.instance_classes) : startswith(class, "db.t")])
  serverless      = var.serverless != null ? [var.serverless] : local.uses_serverless ? [{ min_capacity = 1, max_capacity = 16 }] : []

  log_types = var.logs.create ? var.logs.types : toset([])

  instance_parameter_names = ["neptune_dfe_query_engine", "neptune_result_cache"]
  dynamic_parameter_names  = ["neptune_slow_query_log_threshold"]

  parameter_names = concat(local.instance_parameter_names, local.dynamic_parameter_names, [
    "neptune_autoscaling_config", "neptune_enable_inline_server_generated_edge_id", "neptune_lab_mode", "neptune_lookup_cache", "neptune_ml_endpoint",
    "neptune_ml_iam_role", "neptune_query_timeout", "neptune_streams", "neptune_streams_expiry_days",
  ])

  parameter_ranges = {
    neptune_enable_inline_server_generated_edge_id = [0, 1]
    neptune_lookup_cache                           = [0, 1]
    neptune_query_timeout                          = [10, 2147483647]
    neptune_result_cache                           = [0, 1]
    neptune_slow_query_log_threshold               = [0, 2147483647]
    neptune_streams                                = [0, 1]
    neptune_streams_expiry_days                    = [1, 90]
  }

  caller_parameters = {
    cluster  = { for name, value in var.parameters : name => value if !contains(local.instance_parameter_names, name) }
    instance = { for name, value in var.parameters : name => value if contains(local.instance_parameter_names, name) }
  }

  parameter_group_name         = "${local.cluster_name}-${replace(local.family, ".", "-")}"
  cluster_parameter_group_name = join("-", concat([local.parameter_group_name], length(local.caller_parameters["cluster"]) == 0 ? [] : [substr(md5(join(",", keys(local.caller_parameters["cluster"]))), 0, 6)]))

  cluster_parameters = merge(
    {
      for name, value in local.caller_parameters["cluster"] : name => {
        value        = value
        apply_method = contains(local.dynamic_parameter_names, name) ? "immediate" : "pending-reboot"
      }
    },
    {
      neptune_enable_audit_log      = { value = contains(local.log_types, "audit") ? "1" : "0", apply_method = "pending-reboot" }
      neptune_enable_slow_query_log = contains(local.log_types, "slowquery") ? { value = "info", apply_method = "immediate" } : { value = "disabled", apply_method = "pending-reboot" }
    },
  )

  weekdays            = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
  maintenance_start   = try(index(local.weekdays, substr(var.maintenance_window, 0, 3)) * 1440 + tonumber(substr(var.maintenance_window, 4, 2)) * 60 + tonumber(substr(var.maintenance_window, 7, 2)), 0)
  maintenance_end     = try(index(local.weekdays, substr(var.maintenance_window, 10, 3)) * 1440 + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2)), 0)
  maintenance_minutes = (local.maintenance_end - local.maintenance_start + 10080) % 10080

  alert_events = {
    db-cluster  = ["failover", "maintenance", "notification"]
    db-instance = ["availability", "backup", "configuration change", "creation", "deletion", "failover", "failure", "low storage", "maintenance", "notification", "read replica", "recovery", "restoration"]
  }

  alerts = merge(flatten([
    for label, alert in var.alerts : [
      for source_type, events in local.alert_events : {
        "${label}-${source_type == "db-cluster" ? "cluster" : "instances"}" = merge(alert, { source_type = source_type, events = setintersection(alert.events, events) })
      } if length(setintersection(alert.events, events)) > 0 && (source_type == "db-cluster" || length(var.instances) > 0)
    ]
  ])...)

  data_arn = "arn:${data.aws_partition.current.partition}:neptune-db:${local.region}:${data.aws_caller_identity.current.account_id}:${aws_neptune_cluster.this.cluster_resource_id}/*"

  read_actions = ["neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary", "neptune-db:GetQueryStatus", "neptune-db:GetStatisticsStatus", "neptune-db:ReadDataViaQuery"]

  connect_actions = {
    ReadGraph         = local.read_actions
    ReadAndWriteGraph = concat(["neptune-db:CancelQuery", "neptune-db:DeleteDataViaQuery"], local.read_actions, ["neptune-db:WriteDataViaQuery"])
    LoadGraph         = ["neptune-db:CancelLoaderJob", "neptune-db:GetEngineStatus", "neptune-db:GetLoaderJobStatus", "neptune-db:ListLoaderJobs", "neptune-db:StartLoaderJob"]
  }

  connect_policy_json = {
    for sid, actions in local.connect_actions : sid => var.iam_login ? jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Sid = sid, Effect = "Allow", Action = actions, Resource = local.data_arn }]
    }) : null
  }

  analytics_endpoints = { for label, graph in var.analytics_graphs : label => graph if graph.private_endpoint }
  analytics_arns      = { for label, graph in var.analytics_graphs : label => "arn:${data.aws_partition.current.partition}:neptune-graph:${local.region}:${data.aws_caller_identity.current.account_id}:graph/${graph.id}" }

  analytics_read_actions = [
    "neptune-graph:GetEngineStatus", "neptune-graph:GetGraphSummary", "neptune-graph:GetQueryStatus", "neptune-graph:GetStatisticsStatus", "neptune-graph:ListQueries",
    "neptune-graph:ReadDataViaQuery",
  ]

  analytics_actions = {
    ReadAnalyticsGraph         = local.analytics_read_actions
    ReadAndWriteAnalyticsGraph = concat(["neptune-graph:CancelQuery", "neptune-graph:DeleteDataViaQuery"], local.analytics_read_actions, ["neptune-graph:WriteDataViaQuery"])
  }

  analytics_policy_json = {
    for sid, actions in local.analytics_actions : sid => {
      for label, graph in var.analytics_graphs : label => jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Sid      = sid
          Effect   = "Allow"
          Action   = concat(actions, graph.type == "session" ? ["neptune-graph:StartGraph"] : [])
          Resource = local.analytics_arns[label]
        }]
      })
    }
  }

  analytics_import_arns = [for label, graph in var.analytics_graphs : local.analytics_arns[label] if graph.type == "provisioned"]

  analytics_import_statements = flatten([for import in [var.analytics_import] : [
    { Sid = "ListFiles", Effect = "Allow", Action = ["s3:GetBucketLocation", "s3:ListBucket"], Resource = [import.bucket_arn] },
    { Sid = "ReadFiles", Effect = "Allow", Action = ["s3:GetObject"], Resource = ["${import.bucket_arn}/*"] },
    [for key in [import.kms_key_arn] : { Sid = "DecryptFiles", Effect = "Allow", Action = ["kms:Decrypt"], Resource = [key] } if key != null],
  ] if import != null])

  analytics_import_policy_json = var.analytics_import == null || length(local.analytics_import_arns) == 0 ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "StartImport"
        Effect   = "Allow"
        Action   = ["neptune-graph:GetGraph", "neptune-graph:StartImportTask"]
        Resource = local.analytics_import_arns
      },
      {
        Sid      = "FollowImport"
        Effect   = "Allow"
        Action   = ["neptune-graph:CancelImportTask", "neptune-graph:GetImportTask", "neptune-graph:StartImportTask"]
        Resource = "arn:${data.aws_partition.current.partition}:neptune-graph:${local.region}:${data.aws_caller_identity.current.account_id}:import-task/*"
      },
      {
        Sid       = "PassImportRole"
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = module.analytics_import_role[0].arn
        Condition = { StringEquals = { "iam:PassedToService" = "neptune-graph.amazonaws.com" } }
      },
    ]
  })

  metric_alarms = {
    cache_hit_ratio = {
      metric    = "BufferCacheHitRatio"
      statistic = "Average"
      below     = true
      default   = null
      text      = "percent of the reads come from memory. AWS says to take a larger instance when this stays below 99.9."
    }
    capacity = {
      metric    = "NCUUtilization"
      statistic = "Maximum"
      default   = local.uses_serverless ? 90 : null
      text      = "percent of the largest serverless capacity is in use. Raise serverless.max_capacity, or look for slow queries."
    }
    client_errors = {
      metric    = "TotalClientErrorsPerSec"
      statistic = "Average"
      default   = null
      text      = "requests in a second fail because of the caller, such as a missing right or a wrong query. Look at the logs of the apps."
    }
    cpu = {
      metric    = "CPUUtilization"
      statistic = "Maximum"
      default   = 80
      missing   = "missing"
      text      = "percent CPU on the busiest instance. Look for slow queries, send reads to the reader endpoint, add an instance, or take a larger one."
    }
    free_memory = {
      metric    = "FreeableMemory"
      statistic = "Minimum"
      below     = true
      default   = null
      missing   = "missing"
      text      = "bytes of memory are free on one instance. Look for large queries, or take a larger instance."
    }
    global_lag = {
      metric    = "GlobalDbProgressLag"
      statistic = "Maximum"
      default   = null
      text      = "milliseconds that a Region is behind the primary cluster. A failover would lose these changes. Reduce the writes, or take larger instances there."
    }
    queued_requests = {
      metric    = "MainRequestQueuePendingRequests"
      statistic = "Maximum"
      default   = 100
      text      = "requests wait for a free thread. When the queue is full, Neptune refuses requests. Look for slow queries, add an instance, or take a larger one."
    }
    replica_lag = {
      metric    = "ClusterReplicaLagMaximum"
      statistic = "Maximum"
      default   = length(var.instances) > 1 ? 1000 : null
      text      = "milliseconds that a reader is behind the writer. Its answers are old. Use the same instance class for all instances."
    }
    server_errors = {
      metric    = "TotalServerErrorsPerSec"
      statistic = "Average"
      default   = 0
      text      = "requests in a second fail inside Neptune. Look at the events of the cluster and the slow query log."
    }
    storage_left = {
      metric    = "VolumeBytesLeftTotal"
      statistic = "Minimum"
      below     = true
      default   = 10995116277760
      missing   = "missing"
      text      = "bytes are left before the storage is full. At zero, writes fail. Delete data that nobody needs."
    }
    surplus_credits = {
      metric    = "CPUSurplusCreditsCharged"
      statistic = "Maximum"
      default   = local.uses_burstable ? 0 : null
      text      = "extra CPU credits cost money. db.t3 and db.t4g are too small for this traffic."
    }
  }

  analytics_metric_alarms = {
    client_errors      = { metric = "NumOpenCypherClientErrorsPerSec", default = null, text = "requests in a second fail because of the caller. Look at the logs of the apps." }
    cpu                = { metric = "CPUUtilization", default = null, text = "percent CPU. Take a larger size if requests wait too." }
    queued_requests    = { metric = "NumQueuedRequestsPerSec", default = 0, text = "requests in a second wait, because the graph is busy. Take a larger size, or send fewer queries at a time." }
    server_errors      = { metric = "NumOpenCypherServerErrorsPerSec", default = 0, text = "requests in a second fail inside Neptune Analytics. Look at the queries, then ask AWS support." }
    storage            = { metric = "GraphStorageUsagePercent", default = 80, text = "percent of the memory for data is in use. Near 100, queries run out of memory. Take a larger size, or delete data." }
    throttled_requests = { metric = "NumThrottledRequestsPerSec", default = 0, text = "requests in a second are refused. Take a larger size, or send fewer queries at a time." }
  }

  analytics_alarms = merge([
    for label in keys(var.analytics_graphs) : { for key, alarm in local.analytics_metric_alarms : "${label}_${key}" => merge(alarm, { label = label }) }
  ]...)

  thresholds = merge(
    { for key, alarm in merge(local.metric_alarms, local.analytics_alarms) : key => alarm.default if alarm.default != null },
    var.alarms.thresholds,
  )

  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarms = merge(local.cluster_alarms, {
    for key, alarm in local.analytics_alarms : key => {
      description         = "Neptune Analytics graph ${alarm.label} (${var.analytics_graphs[alarm.label].id}): more than ${local.thresholds[key]} ${alarm.text}"
      comparison_operator = "GreaterThanThreshold"
      threshold           = local.thresholds[key]
      namespace           = "AWS/Neptune"
      metric_name         = alarm.metric
      dimensions          = { GraphIdentifier = var.analytics_graphs[alarm.label].id }
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      treat_missing_data  = "notBreaching"
      metric_queries      = {}
    } if contains(local.alarm_keys, key)
  })

  cluster_alarms = {
    for key, alarm in local.metric_alarms : key => {
      description         = "Neptune cluster ${local.cluster_name}: ${lookup(alarm, "below", false) ? "less" : "more"} than ${local.thresholds[key]} ${alarm.text}"
      comparison_operator = lookup(alarm, "below", false) ? "LessThanThreshold" : "GreaterThanThreshold"
      threshold           = local.thresholds[key]
      namespace           = key == "global_lag" ? null : "AWS/Neptune"
      metric_name         = key == "global_lag" ? null : alarm.metric
      dimensions          = key == "global_lag" ? {} : { DBClusterIdentifier = local.cluster_name }
      statistic           = key == "global_lag" ? null : alarm.statistic
      period              = key == "global_lag" ? null : 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      treat_missing_data  = lookup(alarm, "missing", "notBreaching")

      metric_queries = key != "global_lag" ? {} : {
        lag = {
          expression  = "SELECT MAX(GlobalDbProgressLag) FROM \"AWS/Neptune\" WHERE DBClusterIdentifier = '${local.cluster_name}'"
          label       = "Milliseconds behind the primary cluster"
          period      = 300
          return_data = true
        }
      }
    } if contains(local.alarm_keys, key)
  }
}
