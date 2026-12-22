locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # DB identifiers are at most 63 characters. Longer rendered names keep a readable 57-character
  # prefix (trailing hyphens trimmed so no "--" appears) plus a stable 5-character MD5 suffix.
  identifier = length(local.rendered_name) > 63 ? "${trim(substr(local.rendered_name, 0, 57), "-")}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  subnet_group_name    = "${local.identifier}-sng"
  parameter_group_name = "${local.identifier}-${data.aws_rds_engine_version.this.parameter_group_family}"

  final_snapshot_identifier = coalesce(var.protection.final_snapshot_identifier, "${local.identifier}-final")

  engine_lifecycle_support = var.maintenance.extended_support ? "open-source-rds-extended-support" : "open-source-rds-extended-support-disabled"

  # Built from the identifier, not read from the instance, so the monitoring role trust has no cycle.
  db_instance_arn = "arn:${data.aws_partition.current.partition}:rds:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:db:${local.identifier}"

  monitoring_role_keys = var.monitoring.enhanced_interval > 0 ? toset(["this"]) : toset([])

  rds_os_metrics_log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:RDSOSMetrics"

  # Same actions as the AWS managed policy AmazonRDSEnhancedMonitoringRole, limited to the one
  # Region-wide RDSOSMetrics log group instead of log-group:RDS* in every Region and account.
  monitoring_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "RDSOSMetricsLogGroup"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:PutRetentionPolicy", "logs:DescribeLogStreams"]
        Resource = local.rds_os_metrics_log_group_arn
      },
      {
        Sid      = "RDSOSMetricsLogStreams"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams", "logs:GetLogEvents"]
        Resource = "${local.rds_os_metrics_log_group_arn}:log-stream:*"
      },
    ]
  })

  # Weekly maintenance window as [start, end, duration] in minutes from Monday 00:00 UTC; null when
  # unset or malformed (the format validation reports malformed values). Read by the backup window
  # overlap validation.
  weekdays = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]

  maintenance_window_bounds = var.maintenance.window == null ? null : try([
    for part in split("-", var.maintenance.window) : index(local.weekdays, substr(part, 0, 3)) * 1440 + tonumber(substr(part, 4, 2)) * 60 + tonumber(substr(part, 7, 2))
  ], null)

  maintenance_window_minutes = local.maintenance_window_bounds == null ? null : [
    local.maintenance_window_bounds[0],
    local.maintenance_window_bounds[1],
    (local.maintenance_window_bounds[1] - local.maintenance_window_bounds[0] + 10080) % 10080,
  ]

  alarm_keys = ["cpu_utilization", "free_storage_space", "freeable_memory", "database_connections", "read_latency", "write_latency", "maximum_used_transaction_ids"]

  # database_connections has no default: max_connections depends on the instance class memory.
  alarm_default_thresholds = {
    cpu_utilization              = 90
    free_storage_space           = floor(var.storage.allocated * 1073741824 * 0.1)
    freeable_memory              = 268435456
    database_connections         = null
    read_latency                 = 0.02
    write_latency                = 0.02
    maximum_used_transaction_ids = 1000000000
  }

  alarm_thresholds = merge(local.alarm_default_thresholds, var.alarms.thresholds)

  alarm_definitions = {
    cpu_utilization = {
      description         = "CPU of RDS instance ${local.identifier} is above the threshold for 5 minutes. Find the top queries in Performance Insights, tune or cancel them, or move to a larger instance class."
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      extended_statistic  = null
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
    }
    free_storage_space = {
      description         = "Free storage of RDS instance ${local.identifier} is below the threshold (default 10% of the allocated storage) for 5 minutes. Check storage autoscaling headroom (storage.max_allocated), remove bloat or raise storage.allocated before the instance reaches storage-full."
      metric_name         = "FreeStorageSpace"
      statistic           = "Minimum"
      extended_statistic  = null
      evaluation_periods  = 5
      comparison_operator = "LessThanThreshold"
    }
    freeable_memory = {
      description         = "Freeable memory of RDS instance ${local.identifier} is below the threshold for 15 minutes. Check connection counts and work_mem, shared_buffers and maintenance_work_mem, or move to a larger instance class."
      metric_name         = "FreeableMemory"
      statistic           = "Average"
      extended_statistic  = null
      evaluation_periods  = 15
      comparison_operator = "LessThanThreshold"
    }
    database_connections = {
      description         = "Connections to RDS instance ${local.identifier} are above the threshold for 5 minutes. Check for connection leaks, add pooling (RDS Proxy) or raise max_connections with a larger instance class."
      metric_name         = "DatabaseConnections"
      statistic           = "Average"
      extended_statistic  = null
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
    }
    read_latency = {
      description         = "p90 read latency of RDS instance ${local.identifier} is above the threshold for 5 minutes. Check ReadIOPS against the provisioned IOPS and throughput, missing indexes and cache hit ratio."
      metric_name         = "ReadLatency"
      statistic           = null
      extended_statistic  = "p90"
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
    }
    write_latency = {
      description         = "p90 write latency of RDS instance ${local.identifier} is above the threshold for 5 minutes. Check WriteIOPS against the provisioned IOPS and throughput, checkpoint and WAL settings, and long transactions."
      metric_name         = "WriteLatency"
      statistic           = null
      extended_statistic  = "p90"
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
    }
    maximum_used_transaction_ids = {
      description         = "Used transaction IDs of RDS instance ${local.identifier} are above the threshold. Check autovacuum progress, long-running transactions and abandoned replication slots, and run VACUUM FREEZE before transaction ID wraparound stops writes."
      metric_name         = "MaximumUsedTransactionIDs"
      statistic           = "Average"
      extended_statistic  = null
      evaluation_periods  = 1
      comparison_operator = "GreaterThanThreshold"
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/RDS"
      metric_name         = alarm.metric_name
      dimensions          = { DBInstanceIdentifier = local.identifier }
      statistic           = alarm.statistic
      extended_statistic  = alarm.extended_statistic
      period              = 60
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.evaluation_periods
      comparison_operator = alarm.comparison_operator
      threshold           = local.alarm_thresholds[key]
      treat_missing_data  = "missing"
    } if !contains(var.alarms.disabled, key) && local.alarm_thresholds[key] != null
  } : {}
}
