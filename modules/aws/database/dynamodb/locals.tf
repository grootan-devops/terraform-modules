locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  provisioned  = var.capacity.mode == "provisioned"
  billing_mode = local.provisioned ? "PROVISIONED" : "PAY_PER_REQUEST"

  # Every key attribute of the table and its indexes, once each. The provider rejects an attribute
  # that no key uses and a key without an attribute, so the set is derived, never an input.
  # variables.tf rejects one name with two types, so the first type is the only type.
  attributes = {
    for name, types in {
      for attr in concat(
        [var.key.hash],
        var.key.range == null ? [] : [var.key.range],
        flatten([for gsi in values(var.global_secondary_indexes) : concat(gsi.hash_keys, gsi.range_keys)]),
        [for lsi in values(var.local_secondary_indexes) : lsi.range_key],
      ) : attr.name => attr.type...
    } : name => types[0]
  }

  # Built from the naming formula so the policy and index ARNs are known at plan; the table
  # postcondition checks the formula against the ARN AWS returns.
  table_arn = "arn:${data.aws_partition.current.partition}:dynamodb:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:table/${local.rendered_name}"

  # A replica keeps the table name; its ARN differs only in the Region (the provider builds it the
  # same way).
  replica_arns = {
    for region in keys(var.replicas) : region => "arn:${data.aws_partition.current.partition}:dynamodb:${region}:${data.aws_caller_identity.current.account_id}:table/${local.rendered_name}"
  }

  index_arns = {
    for name in concat(keys(var.global_secondary_indexes), keys(var.local_secondary_indexes)) : name => "${local.table_arn}/index/${name}"
  }

  # Table resource-based policy. Readers get the table and each explicit index ARN (no index/*
  # wildcard); writers get the table only. A statement exists only when its map is non-empty.
  policy_statements = concat(
    length(var.reader_role_arns) == 0 ? [] : [{
      Sid       = "Readers"
      Effect    = "Allow"
      Principal = { AWS = sort(distinct(values(var.reader_role_arns))) }
      Action    = ["dynamodb:BatchGetItem", "dynamodb:GetItem", "dynamodb:Query", "dynamodb:Scan"]
      Resource  = concat([local.table_arn], [for name in sort(keys(local.index_arns)) : local.index_arns[name]])
    }],
    length(var.writer_role_arns) == 0 ? [] : [{
      Sid       = "Writers"
      Effect    = "Allow"
      Principal = { AWS = sort(distinct(values(var.writer_role_arns))) }
      Action    = ["dynamodb:BatchWriteItem", "dynamodb:DeleteItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
      Resource  = [local.table_arn]
    }],
  )

  create_policy = length(local.policy_statements) > 0

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.policy_statements
  })

  policy_role_arns = merge(
    { for label, arn in var.reader_role_arns : "reader_role_arns.${label}" => arn },
    { for label, arn in var.writer_role_arns : "writer_role_arns.${label}" => arn },
  )

  # Contributor Insights: key table for the table itself, the index name for each listed GSI.
  insights = var.contributor_insights.enabled ? {
    for key in concat(["table"], sort(tolist(var.contributor_insights.gsi_names))) : key => key == "table" ? null : key
  } : {}

  # Alarms. Default thresholds are design choices (AWS gives none); alarms.thresholds overrides by key.
  alarm_keys_known = [
    "read_capacity_utilization",
    "read_key_range_throttle",
    "read_max_on_demand_throttle",
    "read_provisioned_throttle",
    "write_capacity_utilization",
    "write_key_range_throttle",
    "write_max_on_demand_throttle",
    "write_provisioned_throttle",
  ]

  alarm_keys = sort(concat(
    ["read_key_range_throttle", "write_key_range_throttle"],
    local.provisioned ? ["read_provisioned_throttle", "write_provisioned_throttle", "read_capacity_utilization", "write_capacity_utilization"] : [],
    !local.provisioned && try(var.capacity.on_demand_max_read_units >= 1, false) ? ["read_max_on_demand_throttle"] : [],
    !local.provisioned && try(var.capacity.on_demand_max_write_units >= 1, false) ? ["write_max_on_demand_throttle"] : [],
  ))

  alarm_dimensions = { TableName = aws_dynamodb_table.this.name }

  throttle_alarms = {
    read_provisioned_throttle = {
      metric_name = "ReadProvisionedThroughputThrottleEvents"
      description = "Reads on DynamoDB table ${local.rendered_name} are throttled above provisioned read capacity. Raise capacity.read_units (and GSI read_units), or move to on-demand; autoscaling is a later release."
    }
    write_provisioned_throttle = {
      metric_name = "WriteProvisionedThroughputThrottleEvents"
      description = "Writes on DynamoDB table ${local.rendered_name} are throttled above provisioned write capacity. Raise capacity.write_units (and GSI write_units), or move to on-demand; autoscaling is a later release."
    }
    read_max_on_demand_throttle = {
      metric_name = "ReadMaxOnDemandThroughputThrottleEvents"
      description = "Reads on DynamoDB table ${local.rendered_name} are throttled at the on-demand maximum. Raise capacity.on_demand_max_read_units (or -1 to remove it) or reduce the read load."
    }
    write_max_on_demand_throttle = {
      metric_name = "WriteMaxOnDemandThroughputThrottleEvents"
      description = "Writes on DynamoDB table ${local.rendered_name} are throttled at the on-demand maximum. Raise capacity.on_demand_max_write_units (or -1 to remove it) or reduce the write load."
    }
    read_key_range_throttle = {
      metric_name = "ReadKeyRangeThroughputThrottleEvents"
      description = "Reads on DynamoDB table ${local.rendered_name} are throttled by partition limits (hot key). Find the hot partition key with Contributor Insights and spread reads across more key values or cache them."
    }
    write_key_range_throttle = {
      metric_name = "WriteKeyRangeThroughputThrottleEvents"
      description = "Writes on DynamoDB table ${local.rendered_name} are throttled by partition limits (hot key). Find the hot partition key with Contributor Insights and spread writes across more key values (write sharding)."
    }
  }

  simple_alarms = {
    for key, alarm in local.throttle_alarms : key => {
      description         = alarm.description
      namespace           = "AWS/DynamoDB"
      metric_name         = alarm.metric_name
      dimensions          = local.alarm_dimensions
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 1)
      treat_missing_data  = "notBreaching"
    }
  }

  # Utilization in percent: consumed units over the period divided by provisioned units per second
  # times the period. ProvisionedReadCapacityUnits is published every 5 minutes.
  utilization_alarms = {
    for direction, label in { read = "Read", write = "Write" } : "${direction}_capacity_utilization" => {
      description                  = "${label} capacity utilization of DynamoDB table ${local.rendered_name} is at or above the threshold. Raise capacity.${direction}_units before throttling starts."
      evaluation_periods           = 3
      datapoints_to_alarm          = 3
      comparison_operator          = "GreaterThanOrEqualToThreshold"
      threshold                    = lookup(var.alarms.thresholds, "${direction}_capacity_utilization", 80)
      treat_missing_data           = "notBreaching"

      metric_queries = {
        m1 = {
          metric_name = "Consumed${label}CapacityUnits"
          namespace   = "AWS/DynamoDB"
          dimensions  = local.alarm_dimensions
          stat        = "Sum"
          period      = 300
          return_data = false
        }
        m2 = {
          metric_name = "Provisioned${label}CapacityUnits"
          namespace   = "AWS/DynamoDB"
          dimensions  = local.alarm_dimensions
          stat        = "Average"
          period      = 300
          return_data = false
        }
        e1 = {
          expression  = "m1 / (m2 * 300) * 100"
          label       = "${label} capacity utilization (%)"
          return_data = true
        }
      }
    }
  }

  alarms = {
    for key, alarm in merge(local.simple_alarms, local.utilization_alarms) : key => alarm
    if contains(local.alarm_keys, key) && !contains(var.alarms.disabled, key)
  }
}
