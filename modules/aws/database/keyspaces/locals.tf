locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Keyspace names allow only letters, digits and underscores, so the keyspace uses underscores
  # while the Name tag keeps the hyphenated rendered_name.
  keyspace_name = "${var.application}_${var.environment}_${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # AWS requires the system* wildcard: CQL drivers read the system keyspaces on every connection.
  system_keyspaces_arn = "arn:${data.aws_partition.current.partition}:cassandra:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:/keyspace/system*"

  kms_via_service = "cassandra.*.${data.aws_partition.current.dns_suffix}"

  # Alarms. Every Keyspaces table metric below carries the Operation dimension, so each alarm sums
  # the four data-plane operations with metric math. Default thresholds are design choices (AWS
  # gives none); alarms.thresholds overrides by key.
  alarm_operations = ["DELETE", "INSERT", "SELECT", "UPDATE"]

  alarm_definitions = {
    system_errors = {
      metric_name = "SystemErrors"
      threshold   = 1
      action      = "Keyspaces returned server-side errors (ServerError). Retry with exponential backoff in the client; if errors persist, check the AWS Health Dashboard and open an AWS Support case."
    }
    read_throttle_events = {
      metric_name = "ReadThrottleEvents"
      threshold   = 10
      action      = "Reads are throttled. On-demand tables throttle when traffic more than doubles the previous peak within 30 minutes or a partition is hot: ramp traffic gradually and spread reads across more partition key values."
    }
    write_throttle_events = {
      metric_name = "WriteThrottleEvents"
      threshold   = 10
      action      = "Writes are throttled. On-demand tables throttle when traffic more than doubles the previous peak within 30 minutes or a partition is hot: ramp traffic gradually and spread writes across more partition key values."
    }
    storage_partition_throughput_exceeded = {
      metric_name = "StoragePartitionThroughputCapacityExceeded"
      threshold   = 10
      action      = "Requests exceed a storage partition's throughput (3,000 RCU or 1,000 WCU per partition). Redesign the partition key so traffic spreads across more partitions."
    }
  }

  alarm_keys = [for key in sort(keys(local.alarm_definitions)) : key if !contains(var.alarms.disabled, key)]

  # One alarm module instance per table; its keys are the alarm keys above.
  alarms = var.alarms.create && length(local.alarm_keys) > 0 ? {
    for table_key in keys(var.tables) : table_key => {
      for key in local.alarm_keys : key => {
        description         = "${local.alarm_definitions[key].metric_name} on Keyspaces table ${local.keyspace_name}.${table_key} is at or above the threshold. ${local.alarm_definitions[key].action}"
        evaluation_periods  = 1
        datapoints_to_alarm = 1
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, key, local.alarm_definitions[key].threshold)
        treat_missing_data  = "notBreaching"

        metric_queries = merge(
          {
            for operation in local.alarm_operations : "m_${lower(operation)}" => {
              metric_name = local.alarm_definitions[key].metric_name
              namespace   = "AWS/Cassandra"
              dimensions = {
                Keyspace  = local.keyspace_name
                TableName = table_key
                Operation = operation
              }
              stat        = "Sum"
              period      = 300
              return_data = false
            }
          },
          {
            e_total = {
              expression  = "SUM([${join(", ", [for operation in local.alarm_operations : "m_${lower(operation)}"])}])"
              label       = "${local.alarm_definitions[key].metric_name} (all operations)"
              return_data = true
            }
          },
        )
      }
    }
  } : {}
}
