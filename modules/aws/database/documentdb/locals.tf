locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # DocumentDB identifiers: 1 to 63 lowercase letters, digits and single hyphens, no trailing hyphen.
  # Longer names keep a readable prefix (trailing hyphens dropped) and a 5-character hash. Instance
  # identifiers are <instance_base>-<n> with a base of at most 57 characters, so at most 60.
  name_hash          = substr(md5(local.rendered_name), 0, 5)
  cluster_identifier = length(local.rendered_name) > 63 ? "${replace(substr(local.rendered_name, 0, 57), "/-+$/", "")}-${local.name_hash}" : local.rendered_name
  instance_base      = length(local.rendered_name) > 57 ? "${replace(substr(local.rendered_name, 0, 51), "/-+$/", "")}-${local.name_hash}" : local.rendered_name

  instances = { for number in range(1, var.ha.instance_count + 1) : tostring(number) => "${local.instance_base}-${number}" }

  # docdb5.0 or docdb8.0; the name carries the family so a new family gets a new group.
  parameter_group_family = "docdb${split(".", var.engine_version)[0]}.0"
  parameter_group_name   = "${local.cluster_identifier}-${replace(local.parameter_group_family, ".", "-")}"

  # Module parameters win over var.parameters (the reserved keys are also rejected there).
  parameters = merge(var.parameters, {
    tls        = var.tls
    audit_logs = var.logging.audit_events
    profiler   = contains(var.logging.exports, "profiler") ? "enabled" : "disabled"
  })

  log_group_names = { for type in var.logging.exports : type => "/aws/docdb/${local.cluster_identifier}/${type}" }

  alarm_thresholds = merge({
    cpu_utilization          = 80
    freeable_memory          = 268435456
    connections_used_percent = 80
    free_local_storage       = 5368709120
    low_mem_throttled        = 0
    replica_lag              = 1000
    # 80 percent of the cluster volume limit: 128 TiB on engine 5.0, 256 TiB on engine 8.0 (limits page).
    volume_bytes_used = startswith(var.engine_version, "8.") ? 225179981368524 : 112589990684262
  }, var.alarms.thresholds)

  # Instance alarms: one per instance, keyed <alarm key>_<instance number>.
  instance_alarms = merge([
    for number, identifier in local.instances : {
      for key, alarm in {
        cpu_utilization = {
          description         = "CPU of DocumentDB instance ${identifier} is at or above ${local.alarm_thresholds.cpu_utilization} percent for 15 minutes. Find slow operations in the profiler log, add indexes or move reads to the reader endpoint, then raise instance_class."
          namespace           = "AWS/DocDB"
          metric_name         = "CPUUtilization"
          statistic           = "Average"
          comparison_operator = "GreaterThanOrEqualToThreshold"
          threshold           = local.alarm_thresholds.cpu_utilization
          dimensions          = { DBInstanceIdentifier = identifier }
          period              = 300
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
        }
        freeable_memory = {
          description         = "Freeable memory of DocumentDB instance ${identifier} is at or below ${local.alarm_thresholds.freeable_memory} bytes for 15 minutes. Check connection and cursor counts and large in-memory sorts; raise instance_class if the working set no longer fits."
          namespace           = "AWS/DocDB"
          metric_name         = "FreeableMemory"
          statistic           = "Minimum"
          comparison_operator = "LessThanOrEqualToThreshold"
          threshold           = local.alarm_thresholds.freeable_memory
          dimensions          = { DBInstanceIdentifier = identifier }
          period              = 300
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
        }
        connections_used_percent = {
          description         = "DocumentDB instance ${identifier} uses at or above ${local.alarm_thresholds.connections_used_percent} percent of its connection limit for 15 minutes. Check client connection pools for leaks or oversized pools; raise instance_class for a higher limit."
          comparison_operator = "GreaterThanOrEqualToThreshold"
          threshold           = local.alarm_thresholds.connections_used_percent
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
          metric_queries = {
            connections = {
              namespace   = "AWS/DocDB"
              metric_name = "DatabaseConnections"
              stat        = "Maximum"
              period      = 300
              dimensions  = { DBInstanceIdentifier = identifier }
            }
            limit = {
              namespace   = "AWS/DocDB"
              metric_name = "DatabaseConnectionsLimit"
              stat        = "Maximum"
              period      = 300
              dimensions  = { DBInstanceIdentifier = identifier }
            }
            used_percent = {
              expression  = "100 * connections / limit"
              label       = "Connections used (percent of limit)"
              return_data = true
            }
          }
        }
        free_local_storage = {
          description         = "Free local storage of DocumentDB instance ${identifier} is at or below ${local.alarm_thresholds.free_local_storage} bytes for 15 minutes. Local storage holds temporary files of sorts and index builds; reduce large sorts or raise instance_class."
          namespace           = "AWS/DocDB"
          metric_name         = "FreeLocalStorage"
          statistic           = "Minimum"
          comparison_operator = "LessThanOrEqualToThreshold"
          threshold           = local.alarm_thresholds.free_local_storage
          dimensions          = { DBInstanceIdentifier = identifier }
          period              = 300
          evaluation_periods  = 3
          treat_missing_data  = "notBreaching"
        }
        low_mem_throttled = {
          description         = "DocumentDB instance ${identifier} throttled operations for low memory (more than ${local.alarm_thresholds.low_mem_throttled} in 5 minutes). Clients see errors or slow requests; reduce concurrent load or raise instance_class."
          namespace           = "AWS/DocDB"
          metric_name         = "LowMemNumOperationsThrottled"
          statistic           = "Sum"
          comparison_operator = "GreaterThanThreshold"
          threshold           = local.alarm_thresholds.low_mem_throttled
          dimensions          = { DBInstanceIdentifier = identifier }
          period              = 300
          evaluation_periods  = 1
          treat_missing_data  = "notBreaching"
        }
      } : "${key}_${number}" => alarm if !contains(var.alarms.disabled, key)
    }
  ]...)

  cluster_alarms = {
    for key, alarm in {
      replica_lag = {
        applies             = var.ha.instance_count > 1
        description         = "Replica lag of DocumentDB cluster ${local.cluster_identifier} is at or above ${local.alarm_thresholds.replica_lag} ms for 15 minutes. Check write load on the primary and replica CPU; lagging replicas serve stale reads. Give replicas the primary's instance_class."
        namespace           = "AWS/DocDB"
        metric_name         = "DBClusterReplicaLagMaximum"
        statistic           = "Maximum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.replica_lag
        dimensions          = { DBClusterIdentifier = local.cluster_identifier }
        period              = 300
        evaluation_periods  = 3
        treat_missing_data  = "notBreaching"
      }
      volume_bytes_used = {
        applies             = true
        description         = "Storage used by DocumentDB cluster ${local.cluster_identifier} is at or above ${local.alarm_thresholds.volume_bytes_used} bytes (default 80 percent of the volume limit: 128 TiB on 5.0, 256 TiB on 8.0). Archive or drop unused collections and indexes; the volume cannot grow past its limit."
        namespace           = "AWS/DocDB"
        metric_name         = "VolumeBytesUsed"
        statistic           = "Maximum"
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = local.alarm_thresholds.volume_bytes_used
        dimensions          = { DBClusterIdentifier = local.cluster_identifier }
        period              = 3600
        evaluation_periods  = 1
        treat_missing_data  = "notBreaching"
      }
      } : key => {
      description         = alarm.description
      namespace           = alarm.namespace
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      comparison_operator = alarm.comparison_operator
      threshold           = alarm.threshold
      dimensions          = alarm.dimensions
      period              = alarm.period
      evaluation_periods  = alarm.evaluation_periods
      treat_missing_data  = alarm.treat_missing_data
    } if alarm.applies && !contains(var.alarms.disabled, key)
  }

  alarms = merge(local.instance_alarms, local.cluster_alarms)
}
