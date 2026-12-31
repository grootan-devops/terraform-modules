locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  table_name    = coalesce(var.table_name, local.rendered_name)

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  customer_keys = var.encryption == "customer_key" ? merge(
    { table = var.kms_key_arn },
    { for region, replica in var.replicas : region => replica.kms_key_arn },
  ) : {}

  provisioned = var.capacity.mode == "provisioned"

  scaling = local.provisioned ? {
    read  = merge(var.capacity.read, { label = "Read", highest = max(var.capacity.read.max, values(var.capacity.read.schedules)[*].max...) })
    write = merge(var.capacity.write, { label = "Write", highest = max(var.capacity.write.max, values(var.capacity.write.schedules)[*].max...) })
  } : {}

  scaling_schedules = merge([
    for key, scaling in local.scaling : { for label, item in scaling.schedules : "${key}/${label}" => merge(item, { scaling = key, label = label, limits = [scaling.min, scaling.max] }) }
  ]...)

  key_attributes = {
    for name, types in {
      for key in concat(
        [var.partition_key],
        var.sort_key == null ? [] : [var.sort_key],
        flatten([for index in values(var.global_indexes) : concat(index.partition_keys, index.sort_keys)]),
        [for index in values(var.local_indexes) : index.sort_key],
      ) : key.name => key.type...
    } : name => types[0]
  }

  projections = {
    for name, attributes in merge(
      { for name, index in var.global_indexes : name => index.attributes },
      { for name, index in var.local_indexes : name => index.attributes },
    ) : name => attributes == null ? "ALL" : length(attributes) == 0 ? "KEYS_ONLY" : "INCLUDE"
  }

  copies_with_stream = length(var.replicas) > 0 && var.strong_consistency == null
  stream_view_type   = var.stream != null ? var.stream.view_type : local.copies_with_stream ? "NEW_AND_OLD_IMAGES" : null
  stream_actions     = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]

  insights = var.contributor_insights.enabled ? merge(
    { table = null },
    { for name in var.contributor_insights.indexes : "index/${name}" => name },
  ) : {}
}

locals {
  arn_parts = split(":", aws_dynamodb_table.this.arn)

  table_arns = merge(
    { table = aws_dynamodb_table.this.arn },
    { for region in keys(var.replicas) : region => join(":", concat(slice(local.arn_parts, 0, 3), [region], slice(local.arn_parts, 4, length(local.arn_parts)))) },
  )

  has_indexes = length(var.global_indexes) + length(var.local_indexes) > 0

  access = {
    reader = {
      sid     = "ReadItems"
      arns    = var.reader_arns
      actions = ["dynamodb:BatchGetItem", "dynamodb:ConditionCheckItem", "dynamodb:DescribeTable", "dynamodb:GetItem", "dynamodb:PartiQLSelect", "dynamodb:Query", "dynamodb:Scan"]
      indexes = local.has_indexes
    }

    writer = {
      sid     = "WriteItems"
      arns    = var.writer_arns
      actions = ["dynamodb:BatchWriteItem", "dynamodb:ConditionCheckItem", "dynamodb:DeleteItem", "dynamodb:DescribeTable", "dynamodb:PartiQLDelete", "dynamodb:PartiQLInsert", "dynamodb:PartiQLUpdate", "dynamodb:PutItem", "dynamodb:UpdateItem"]
      indexes = false
    }
  }

  key_statements = [
    for arns in [distinct(values(local.customer_keys))] : {
      Sid       = "KeyOfTable"
      Effect    = "Allow"
      Action    = ["kms:Decrypt"]
      Resource  = arns
      Condition = { StringEquals = { "kms:EncryptionContext:aws:dynamodb:tableName" = local.table_name } }
    } if length(arns) > 0
  ]

  access_policy_json = {
    for level, access in local.access : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = access.sid
          Effect   = "Allow"
          Action   = access.actions
          Resource = concat(values(local.table_arns), access.indexes ? [for arn in values(local.table_arns) : "${arn}/index/*"] : [])
        }],
        local.key_statements,
      )
    })
  }

  has_policy = length(var.reader_arns) + length(var.writer_arns) + length(var.policy_statements) > 0

  table_policies = {
    for place, arn in local.table_arns : place => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          for access in values(local.access) : {
            Sid       = access.sid
            Effect    = "Allow"
            Principal = { AWS = sort(distinct(values(access.arns))) }
            Action    = access.actions
            Resource  = concat([arn], access.indexes ? ["${arn}/index/*"] : [])
          } if length(access.arns) > 0
        ],
        [
          for label, statement in var.policy_statements : merge(
            {
              Sid      = label
              Effect   = statement.effect
              Action   = statement.actions
              Resource = contains(statement.actions, "dynamodb:DescribeExport") ? ["*"] : concat([arn], local.has_indexes ? ["${arn}/index/*"] : [])
              Principal = {
                for type in distinct(statement.principals[*].type) : type => flatten([for principal in statement.principals : principal.identifiers if principal.type == type])
              }
            },
            length(statement.conditions) == 0 ? {} : {
              Condition = {
                for test in distinct(statement.conditions[*].test) : test => {
                  for condition in statement.conditions : condition.variable => condition.values if condition.test == test
                }
              }
            },
          )
        ],
      )
    })
  }

  table_requests  = { requestParameters = { tableName = [local.table_name, aws_dynamodb_table.this.arn] } }
  policy_requests = { requestParameters = { resourceArn = [aws_dynamodb_table.this.arn] } }

  alert_patterns = {
    deleted        = merge(local.table_requests, { eventName = ["DeleteTable"] })
    changed        = merge(local.table_requests, { eventName = ["UpdateTable", "UpdateTimeToLive"] })
    backup_changed = merge(local.table_requests, { eventName = ["UpdateContinuousBackups"] })
    policy_changed = merge(local.policy_requests, { eventName = ["DeleteResourcePolicy", "PutResourcePolicy"] })
  }
}

locals {
  capacity_alarms = {
    for direction, scaling in local.scaling : "${direction}_capacity" => {
      threshold   = 90
      description = "${scaling.label}s use most of capacity.${direction}.max (${scaling.highest} units, with its schedules). Raise max before requests are refused, or change to on_demand."
      queries = {
        used = {
          metric_name = "Consumed${scaling.label}CapacityUnits"
          namespace   = "AWS/DynamoDB"
          dimensions  = { TableName = local.table_name }
          stat        = "Sum"
          period      = 300
        }

        percent = {
          expression  = "used / 300 / ${scaling.highest} * 100"
          label       = "Percent of capacity.${direction}.max"
          return_data = true
        }
      }
    }
  }

  query_alarms = {
    read_throttles = {
      select      = "SUM(ReadThrottleEvents)"
      dimensions  = "TableName"
      threshold   = 1
      description = "Reads of the table are refused. Look in Contributor Insights if one key gets most reads, and if max_read_units or capacity.read.max is too low."
      enabled     = true
    }

    write_throttles = {
      select      = "SUM(WriteThrottleEvents)"
      dimensions  = "TableName"
      threshold   = 1
      description = "Writes to the table are refused. Look in Contributor Insights if one key gets most writes, and if max_write_units or capacity.write.max is too low."
      enabled     = true
    }

    index_read_throttles = {
      select      = "SUM(ReadThrottleEvents)"
      dimensions  = "GlobalSecondaryIndexName, TableName"
      threshold   = 1
      description = "Reads of a global index are refused. Find the index in the metrics of the table, then raise its read_units or max_read_units."
      enabled     = length(var.global_indexes) > 0
    }

    index_write_throttles = {
      select      = "SUM(WriteThrottleEvents)"
      dimensions  = "GlobalSecondaryIndexName, TableName"
      threshold   = 1
      description = "A global index is too slow for the writes, and AWS then also refuses writes to the table. Find the index in the metrics of the table, then raise its write_units or max_write_units."
      enabled     = length(var.global_indexes) > 0
    }

    system_errors = {
      select      = "SUM(SystemErrors)"
      dimensions  = "Operation, TableName"
      threshold   = 5
      description = "DynamoDB answers with server errors. Look at the AWS Health Dashboard, and check that the app tries again."
      enabled     = true
    }

    replication_delay = {
      select      = "MAX(ReplicationLatency)"
      dimensions  = "ReceivingRegion, TableName"
      threshold   = 60000
      description = "Changes need too long to reach another Region. Look at the AWS Health Dashboard, and check that the keys of all Regions are enabled."
      enabled     = local.copies_with_stream
    }

    kinesis_delay = {
      select      = "MAX(AgeOfOldestUnreplicatedRecord)"
      dimensions  = "DelegatedOperation, TableName"
      threshold   = 3600000
      description = "Changes wait to get into the Kinesis stream. Give the stream more capacity, and check that its key is enabled. After 168 hours changes are lost."
      enabled     = var.kinesis_stream != null
    }
  }

  possible_alarms = merge(
    local.capacity_alarms,
    {
      for key, alarm in local.query_alarms : key => {
        threshold   = alarm.threshold
        description = alarm.description
        queries = {
          total = {
            expression  = "SELECT ${alarm.select} FROM SCHEMA(\"AWS/DynamoDB\", ${alarm.dimensions}) WHERE TableName = '${local.table_name}'"
            label       = key
            period      = 300
            return_data = true
          }
        }
      } if alarm.enabled
    },
  )

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = alarm.description
      metric_queries      = alarm.queries
      evaluation_periods  = 3
      datapoints_to_alarm = 2
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
