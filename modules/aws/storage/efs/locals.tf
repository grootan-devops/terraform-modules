locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  transition_days = ["AFTER_1_DAY", "AFTER_7_DAYS", "AFTER_14_DAYS", "AFTER_30_DAYS", "AFTER_60_DAYS", "AFTER_90_DAYS", "AFTER_180_DAYS", "AFTER_270_DAYS", "AFTER_365_DAYS"]

  # One transition per lifecycle_policy block, in a fixed order. NONE turns a transition off and is
  # never sent.
  lifecycle_policies = [
    for field in ["transition_to_ia", "transition_to_archive", "transition_to_primary_storage_class"] : {
      field = field
      value = var.lifecycle_policy[field]
    } if var.lifecycle_policy[field] != "NONE"
  ]

  client_actions = {
    read  = ["elasticfilesystem:ClientMount"]
    write = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite"]
    root  = ["elasticfilesystem:ClientMount", "elasticfilesystem:ClientWrite", "elasticfilesystem:ClientRootAccess"]
  }

  # One Allow per distinct (access level, access point) pair, keyed by its Sid.
  client_groups = {
    for client in values(var.client_role_arns) :
    "Client${title(client.access)}${client.access_point_key == null ? "" : client.access_point_key}" => client...
  }

  policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Principal = "*"
          Action    = "elasticfilesystem:*"
          Resource  = aws_efs_file_system.this.arn
          Condition = { Bool = { "aws:SecureTransport" = "false" } }
        },
      ],
      [
        for sid, clients in local.client_groups : {
          Sid       = sid
          Effect    = "Allow"
          Principal = { AWS = sort([for client in clients : client.arn]) }
          Action    = local.client_actions[clients[0].access]
          Resource  = aws_efs_file_system.this.arn
          Condition = merge(
            { Bool = { "elasticfilesystem:AccessedViaMountTarget" = "true" } },
            [
              for key in compact([clients[0].access_point_key]) : {
                StringEquals = { "elasticfilesystem:AccessPointArn" = aws_efs_access_point.this[key].arn }
              }
            ]...
          )
        }
      ],
    )
  })

  # burst_credit_balance exists only in bursting mode: no burst credits accrue under Elastic or
  # Provisioned throughput.
  alarm_keys = concat(["percent_io_limit", "throughput_utilization", "client_connections"], var.throughput.mode == "bursting" ? ["burst_credit_balance"] : [])

  alarm_definitions = {
    percent_io_limit = {
      description         = "EFS file system ${local.rendered_name} is close to the General Purpose I/O limit (PercentIOLimit at or above the threshold, percent). Spread the load across more clients or directories, or request a quota increase: https://docs.aws.amazon.com/efs/latest/ug/limits.html"
      namespace           = "AWS/EFS"
      metric_name         = "PercentIOLimit"
      dimensions          = { FileSystemId = aws_efs_file_system.this.id }
      statistic           = "Average"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "percent_io_limit", 90)
      treat_missing_data  = "notBreaching"
    }
    throughput_utilization = {
      description         = "EFS file system ${local.rendered_name} uses at least the threshold percent of its permitted throughput (MeteredIOBytes per second against PermittedThroughput). Raise throughput.provisioned_mibps, or move to Elastic throughput."
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "throughput_utilization", 80)
      treat_missing_data  = "notBreaching"
      metric_queries = {
        m1 = {
          metric_name = "MeteredIOBytes"
          namespace   = "AWS/EFS"
          dimensions  = { FileSystemId = aws_efs_file_system.this.id }
          stat        = "Sum"
          period      = 300
          return_data = false
        }
        m2 = {
          metric_name = "PermittedThroughput"
          namespace   = "AWS/EFS"
          dimensions  = { FileSystemId = aws_efs_file_system.this.id }
          stat        = "Average"
          period      = 300
          return_data = false
        }
        e1 = {
          expression  = "(m1/PERIOD(m1))*100/m2"
          label       = "Throughput utilization (%)"
          return_data = true
        }
      }
    }
    burst_credit_balance = {
      description         = "EFS file system ${local.rendered_name} has used up its burst credits (BurstCreditBalance at or below the threshold, bytes); throughput falls to the baseline rate. Switch throughput.mode to elastic or provisioned."
      namespace           = "AWS/EFS"
      metric_name         = "BurstCreditBalance"
      dimensions          = { FileSystemId = aws_efs_file_system.this.id }
      statistic           = "Minimum"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "burst_credit_balance", 0)
      treat_missing_data  = "notBreaching"
    }
    client_connections = {
      description         = "EFS file system ${local.rendered_name} has at least the threshold number of client connections (quota 25,000 per file system). Reduce mounts or shard the workload across file systems."
      namespace           = "AWS/EFS"
      metric_name         = "ClientConnections"
      dimensions          = { FileSystemId = aws_efs_file_system.this.id }
      statistic           = "Sum"
      period              = 60
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, "client_connections", 20000)
      treat_missing_data  = "notBreaching"
    }
  }

  alarms = { for key, alarm in local.alarm_definitions : key => alarm if contains(local.alarm_keys, key) && !contains(var.alarms.disabled, key) }
}
