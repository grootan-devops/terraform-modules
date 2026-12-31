locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  cluster_name  = coalesce(var.cluster_name, local.rendered_name)
  password      = one(ephemeral.aws_secretsmanager_secret_version.master[*].secret_string)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  family = "docdb${join(".", slice(split(".", var.engine_version), 0, 2))}"

  max_tib = tonumber(split(".", var.engine_version)[0]) >= 8 ? 256 : 128

  instance_class_pattern = "^db\\.(serverless|t3\\.medium|t4g\\.medium|(r5|r6g|r6gd|r8g)\\.([0-9]*x)?large)$"

  instance_classes = { for label, instance in var.instances : label => coalesce(instance.instance_class, var.instance_class) }
  zones            = distinct(data.aws_subnet.this[*].availability_zone)
  instance_zones   = { for index, label in keys(var.instances) : label => local.zones[index % length(local.zones)] }

  uses_serverless = contains(concat([var.instance_class], values(local.instance_classes)), "db.serverless")
  uses_burstable  = anytrue([for class in values(local.instance_classes) : startswith(class, "db.t")])
  serverless      = var.serverless != null ? [var.serverless] : local.uses_serverless ? [{ min_capacity = 0.5, max_capacity = 16 }] : []

  log_types = var.logs.create ? var.logs.types : toset([])

  static_parameters = ["tls"]

  default_parameters = { for family in [local.family] : "default_collection_compression" => "enabled" if family == "docdb5.0" }

  cluster_parameters = merge(local.default_parameters, var.parameters, {
    tls                   = { "1.2" = "tls1.2+", "1.3" = "tls1.3+", fips = "fips-140-3" }[var.minimum_tls]
    audit_logs            = contains(local.log_types, "audit") ? join(",", sort(var.logs.audit_events)) : "none"
    profiler              = contains(local.log_types, "profiler") ? "enabled" : "disabled"
    profiler_threshold_ms = tostring(var.logs.slow_ms)
  })

  weekdays            = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
  maintenance_start   = try(index(local.weekdays, substr(var.maintenance_window, 0, 3)) * 1440 + tonumber(substr(var.maintenance_window, 4, 2)) * 60 + tonumber(substr(var.maintenance_window, 7, 2)), 0)
  maintenance_end     = try(index(local.weekdays, substr(var.maintenance_window, 10, 3)) * 1440 + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2)), 0)
  maintenance_minutes = (local.maintenance_end - local.maintenance_start + 10080) % 10080

  alert_events = {
    db-cluster  = ["creation", "deletion", "failover", "maintenance", "notification"]
    db-instance = ["availability", "configuration change", "creation", "deletion", "failure", "notification", "recovery", "security patching"]
  }

  alerts = merge(flatten([
    for label, alert in var.alerts : [
      for source_type, events in local.alert_events : {
        "${label}-${source_type == "db-cluster" ? "cluster" : "instances"}" = merge(alert, { source_type = source_type, events = setintersection(alert.events, events) })
      } if length(setintersection(alert.events, events)) > 0 && (source_type == "db-cluster" || length(var.instances) > 0)
    ]
  ])...)

  metric_alarms = {
    cache_hit_ratio   = { metric = "BufferCacheHitRatio", statistic = "Average", below = true, default = null, text = "percent of the reads come from memory. Take a larger instance, or db.r6gd with a fast local disk." }
    capacity          = { metric = "DCUUtilization", statistic = "Maximum", default = local.uses_serverless ? 90 : null, text = "percent of the largest serverless capacity is in use. Raise serverless.max_capacity, or look for slow queries." }
    connections       = { metric = "DatabaseConnections", statistic = "Maximum", default = null, text = "connections on one instance. Close them in the app, share them between requests, or take a larger instance." }
    cpu               = { metric = "CPUUtilization", statistic = "Maximum", default = 80, missing = "missing", text = "percent CPU on the busiest instance. Look for queries without an index, send reads to the reader endpoint, or take a larger instance." }
    free_memory       = { metric = "FreeableMemory", statistic = "Minimum", below = true, default = null, missing = "missing", text = "bytes of memory are free on one instance. Look for large queries, or take a larger instance." }
    low_memory        = { metric = "LowMemNumOperationsThrottled", statistic = "Maximum", default = 0, text = "operations were slowed down, because an instance has too little memory. Take a larger instance, or raise serverless.min_capacity." }
    replica_lag       = { metric = "DBClusterReplicaLagMaximum", statistic = "Maximum", default = length(var.instances) > 1 ? 1000 : null, text = "milliseconds that a reader is behind the writer. Its answers are old. Use the same instance class for all instances, and look for long queries on the readers." }
    stored_bytes      = { metric = "VolumeBytesUsed", statistic = "Maximum", default = local.max_tib * 0.8 * pow(1024, 4), missing = "missing", text = "bytes are stored. AWS allows ${local.max_tib} TiB for a cluster of this version. Delete data that nobody needs, or split it over more clusters." }
    surplus_credits   = { metric = "CPUSurplusCreditsCharged", statistic = "Maximum", default = local.uses_burstable ? 0 : null, text = "extra CPU credits cost money. db.t3 and db.t4g are too small for this traffic." }
    timed_out_cursors = { metric = "DatabaseCursorsTimedOut", statistic = "Sum", default = null, text = "cursors ended because nobody read them on. Close cursors in the app, or read smaller pages." }
  }

  thresholds = merge({ for key, alarm in local.metric_alarms : key => alarm.default if alarm.default != null }, var.alarms.thresholds)
  alarm_keys = var.alarms.create ? setsubtract(keys(local.thresholds), var.alarms.disabled) : toset([])

  alarm_targets = merge(
    { for key in local.alarm_keys : key => { alarm = key, dimensions = { DBClusterIdentifier = local.cluster_name } } if key != "capacity" },
    { for label, class in local.instance_classes : "capacity_${label}" => { alarm = "capacity", dimensions = { DBInstanceIdentifier = "${local.cluster_name}-${label}" } } if class == "db.serverless" && contains(local.alarm_keys, "capacity") },
  )

  alarms = {
    for name, target in local.alarm_targets : name => merge([for key, alarm in local.metric_alarms : {
      description         = "DocumentDB ${key == "capacity" ? "instance ${target.dimensions.DBInstanceIdentifier}" : "cluster ${local.cluster_name}"}: ${lookup(alarm, "below", false) ? "less" : "more"} than ${local.thresholds[key]} ${alarm.text}"
      comparison_operator = lookup(alarm, "below", false) ? "LessThanThreshold" : "GreaterThanThreshold"
      threshold           = local.thresholds[key]
      namespace           = "AWS/DocDB"
      metric_name         = alarm.metric
      dimensions          = target.dimensions
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      treat_missing_data  = lookup(alarm, "missing", "notBreaching")
    } if key == target.alarm]...)
  }
}
