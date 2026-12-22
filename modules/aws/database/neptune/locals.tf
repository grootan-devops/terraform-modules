locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Neptune identifiers: 1 to 63 lowercase letters, digits and single hyphens. Longer names keep a
  # readable prefix (trailing hyphens dropped, so no double hyphen) and a 5-character hash.
  name_hash          = substr(md5(local.rendered_name), 0, 5)
  cluster_identifier = length(local.rendered_name) > 63 ? "${replace(substr(local.rendered_name, 0, 57), "/-+$/", "")}-${local.name_hash}" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  is_serverless = var.capacity.instance_class == "db.serverless"
  serverless    = var.capacity.serverless != null ? var.capacity.serverless : { min_capacity = 1, max_capacity = 16 }

  # The engine lookup returns the family (neptune1.4); the fallback follows the documented naming
  # (neptune1 before 1.2.0.0, neptune<major>.<minor> after).
  engine_version_parts   = split(".", var.database.engine_version)
  derived_family         = try(tonumber(local.engine_version_parts[1]) < 2, false) ? "neptune${local.engine_version_parts[0]}" : "neptune${local.engine_version_parts[0]}.${try(local.engine_version_parts[1], "0")}"
  parameter_group_family = coalesce(data.aws_neptune_engine_version.this.parameter_group_family, local.derived_family)
  parameter_group_name   = "${local.cluster_identifier}-${replace(local.parameter_group_family, "/[^a-z0-9-]/", "-")}"

  # Audit logging is static (applied at reboot) and is set before any instance exists. Slow-query
  # logging is dynamic and follows logging.exports, so an exported slowquery group receives entries.
  cluster_parameters = merge(
    {
      for key, value in var.parameters : key => {
        value        = value
        apply_method = key == "neptune_query_timeout" ? "pending-reboot" : "immediate"
      }
    },
    {
      neptune_enable_audit_log      = { value = "1", apply_method = "pending-reboot" }
      neptune_enable_slow_query_log = { value = contains(var.logging.exports, "slowquery") ? "info" : "disabled", apply_method = "immediate" }
    },
  )

  log_group_names = { for type in var.logging.exports : type => "/aws/neptune/${local.cluster_identifier}/${type}" }

  # i1 is the writer (promotion tier 0); readers i2..iN follow round-robin over the sorted AZs.
  # The AZ applies at create only (ignore_changes on the instance), so a new subnet never moves one.
  availability_zones = sort(distinct([for subnet in data.aws_subnet.this : subnet.availability_zone]))
  instance_keys      = [for index in range(var.ha.reader_count + 1) : "i${index + 1}"]
  instances = {
    for index, key in local.instance_keys : key => {
      identifier        = length("${local.rendered_name}-${key}") > 63 ? "${replace(substr(local.rendered_name, 0, 56 - length(key)), "/-+$/", "")}-${local.name_hash}-${key}" : "${local.rendered_name}-${key}"
      promotion_tier    = index == 0 ? 0 : var.ha.reader_promotion_tier
      availability_zone = local.availability_zones[index % length(local.availability_zones)]
    }
  }

  alarm_definitions = {
    cpu_utilization = {
      applies             = true
      metric_name         = "CPUUtilization"
      statistic           = "Average"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 80
      dimensions          = { DBClusterIdentifier = local.cluster_identifier, Role = "WRITER" }
      description         = "Writer CPU of Neptune cluster ${local.cluster_identifier} is at or above the threshold (percent) for 15 minutes. Check slow queries (slowquery log) and the query mix, move reads to the reader endpoint, then raise capacity (capacity.instance_class or capacity.serverless.max_capacity)."
    }
    freeable_memory = {
      applies             = true
      metric_name         = "FreeableMemory"
      statistic           = "Minimum"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 268435456
      dimensions          = { DBClusterIdentifier = local.cluster_identifier, Role = "WRITER" }
      description         = "Writer freeable memory of Neptune cluster ${local.cluster_identifier} is at or below the threshold (bytes) for 15 minutes. Look for large traversals and concurrent queries, lower neptune_query_timeout, or raise capacity."
    }
    volume_bytes_left = {
      applies             = true
      metric_name         = "VolumeBytesLeftTotal"
      statistic           = "Minimum"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 10995116277760
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Neptune cluster ${local.cluster_identifier} has at or below the threshold (bytes) of cluster volume space left. Delete or archive unused graph data; the volume cannot grow past its limit and writes fail when it is full."
    }
    replica_lag = {
      applies             = var.ha.reader_count >= 1
      metric_name         = "ClusterReplicaLagMaximum"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1000
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Replica lag of Neptune cluster ${local.cluster_identifier} is at or above the threshold (milliseconds) for 15 minutes. Check the writer's write load and reader CPU; lagging readers serve stale reads and fail over slower. Give readers the writer's capacity."
    }
    ncu_utilization = {
      applies             = local.is_serverless
      metric_name         = "NCUUtilization"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 90
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Neptune Serverless cluster ${local.cluster_identifier} uses at or above the threshold (percent of capacity.serverless.max_capacity) for 15 minutes. Raise capacity.serverless.max_capacity or reduce load."
    }
    main_request_queue = {
      applies             = true
      metric_name         = "MainRequestQueuePendingRequests"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 100
      dimensions          = { DBClusterIdentifier = local.cluster_identifier }
      description         = "Requests are queuing on Neptune cluster ${local.cluster_identifier} (pending requests at or above the threshold for 15 minutes); Neptune throttles when the queue is full. Find long-running queries (status API, slowquery log), add readers for read load, or raise capacity."
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/Neptune"
      metric_name         = alarm.metric_name
      statistic           = alarm.statistic
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      dimensions          = alarm.dimensions
      period              = 300
      evaluation_periods  = 3
      treat_missing_data  = "notBreaching"
    } if alarm.applies && !contains(var.alarms.disabled, key)
  }

  # Neptune data-plane resources are the cluster resource ID followed by a path; AWS requires the
  # /* suffix to match every path. The module never attaches these policies.
  data_resource = "arn:${data.aws_partition.current.partition}:neptune-db:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:${aws_neptune_cluster.this.cluster_resource_id}/*"
  read_actions  = ["neptune-db:ReadDataViaQuery", "neptune-db:GetQueryStatus", "neptune-db:GetEngineStatus", "neptune-db:GetGraphSummary"]
  write_actions = concat(local.read_actions, ["neptune-db:WriteDataViaQuery", "neptune-db:DeleteDataViaQuery"])

  consumer_policy_json = var.access.iam_database_authentication ? {
    read = jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Sid = "NeptuneRead", Effect = "Allow", Action = local.read_actions, Resource = local.data_resource }]
    })
    write = jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Sid = "NeptuneReadWrite", Effect = "Allow", Action = local.write_actions, Resource = local.data_resource }]
    })
  } : null
}
