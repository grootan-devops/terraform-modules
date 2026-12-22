locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  stream_mode = var.capacity.mode == "provisioned" ? "PROVISIONED" : "ON_DEMAND"

  # Sub-resource names (standard 12): the stream name plus the consumers key as suffix.
  consumer_names = { for key in keys(var.consumers) : key => "${local.rendered_name}-${key}" }

  producer_actions     = ["kinesis:DescribeStreamSummary", "kinesis:ListShards", "kinesis:PutRecord", "kinesis:PutRecords"]
  consumer_actions     = ["kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
  efo_stream_actions   = ["kinesis:DescribeStreamSummary", "kinesis:ListShards"]
  efo_consumer_actions = ["kinesis:DescribeStreamConsumer", "kinesis:SubscribeToShard"]

  # Counts come from the map lengths, which are known at plan even when a role ARN is not.
  efo_role_count       = sum(concat([0], [for consumer in values(var.consumers) : length(consumer.role_arns)]))
  stream_policy_needed = length(var.producer_role_arns) + length(var.consumer_role_arns) + local.efo_role_count > 0

  role_arns = distinct(concat(
    values(var.producer_role_arns),
    values(var.consumer_role_arns),
    flatten([for consumer in values(var.consumers) : values(consumer.role_arns)]),
  ))

  stream_policy_candidates = [
    {
      sid        = "Producers"
      role_count = length(var.producer_role_arns)
      principals = sort(distinct(values(var.producer_role_arns)))
      actions    = local.producer_actions
    },
    {
      sid        = "Consumers"
      role_count = length(var.consumer_role_arns)
      principals = sort(distinct(values(var.consumer_role_arns)))
      actions    = local.consumer_actions
    },
    {
      sid        = "EnhancedFanOutConsumers"
      role_count = local.efo_role_count
      principals = sort(distinct(flatten([for consumer in values(var.consumers) : values(consumer.role_arns)])))
      actions    = local.efo_stream_actions
    },
  ]

  stream_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for statement in local.stream_policy_candidates : {
        Sid       = statement.sid
        Effect    = "Allow"
        Principal = { AWS = statement.principals }
        Action    = statement.actions
        Resource  = aws_kinesis_stream.this.arn
      } if statement.role_count > 0
    ]
  })

  consumer_resource_policy_json = {
    for name, consumer in var.consumers : name => jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid       = "EnhancedFanOutConsumer"
        Effect    = "Allow"
        Principal = { AWS = sort(distinct(values(consumer.role_arns))) }
        Action    = local.efo_consumer_actions
        Resource  = aws_kinesis_stream_consumer.this[name].arn
      }]
    }) if length(consumer.role_arns) > 0
  }

  # Kinesis calls KMS with the stream ARN as encryption context, so key access is scoped to this stream.
  kms_stream_condition = {
    StringEquals = {
      "kms:EncryptionContext:aws:kinesis:arn" = aws_kinesis_stream.this.arn
    }
  }

  producer_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "StreamWrite"
        Effect   = "Allow"
        Action   = local.producer_actions
        Resource = aws_kinesis_stream.this.arn
      },
      {
        Sid       = "KeyGenerateDataKey"
        Effect    = "Allow"
        Action    = ["kms:GenerateDataKey"]
        Resource  = data.aws_kms_key.this.arn
        Condition = local.kms_stream_condition
      },
    ]
  })

  consumer_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "StreamRead"
        Effect   = "Allow"
        Action   = local.consumer_actions
        Resource = aws_kinesis_stream.this.arn
      },
      {
        Sid       = "KeyDecrypt"
        Effect    = "Allow"
        Action    = ["kms:Decrypt"]
        Resource  = data.aws_kms_key.this.arn
        Condition = local.kms_stream_condition
      },
    ]
  })

  consumer_efo_policy_json = {
    for name, consumer in aws_kinesis_stream_consumer.this : name => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "StreamDescribe"
          Effect   = "Allow"
          Action   = local.efo_stream_actions
          Resource = aws_kinesis_stream.this.arn
        },
        {
          Sid      = "ConsumerSubscribe"
          Effect   = "Allow"
          Action   = local.efo_consumer_actions
          Resource = consumer.arn
        },
        {
          Sid       = "KeyDecrypt"
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = data.aws_kms_key.this.arn
          Condition = local.kms_stream_condition
        },
      ]
    })
  }

  # Half the fixed 24-hour retention, in milliseconds: the default lag threshold before records expire.
  alarm_lag_threshold_ms = 43200000

  stream_alarm_catalog = {
    iterator_age = {
      metric_name         = "GetRecords.IteratorAgeMilliseconds"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_lag_threshold_ms
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "Shared-throughput readers of stream ${local.rendered_name} are behind: the oldest record returned by GetRecords is older than the threshold (milliseconds). Records expire after 24 hours. Check reader errors and throughput, scale the readers, move busy readers to enhanced fan-out consumers, or add shards in provisioned mode."
    }
    write_throttled = {
      metric_name         = "WriteProvisionedThroughputExceeded"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "Writes to stream ${local.rendered_name} are throttled. Check for hot partition keys, make producers retry with backoff, and in provisioned mode raise capacity.shard_count."
    }
    read_throttled = {
      metric_name         = "ReadProvisionedThroughputExceeded"
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "GetRecords calls on stream ${local.rendered_name} are throttled. Reduce the number of shared-throughput readers, move readers to enhanced fan-out consumers, or raise capacity.shard_count in provisioned mode."
    }
    put_record_success = {
      metric_name         = "PutRecord.Success"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      threshold           = 0.99
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "PutRecord calls to stream ${local.rendered_name} are failing. Check producer errors for throttling, KMS access (kms:GenerateDataKey on the stream key, key enabled) and the stream status."
    }
    put_records_success = {
      metric_name         = "PutRecords.Success"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      threshold           = 0.99
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "PutRecords calls to stream ${local.rendered_name} are failing. Check producer errors for throttling, KMS access (kms:GenerateDataKey on the stream key, key enabled) and the stream status."
    }
    get_records_success = {
      metric_name         = "GetRecords.Success"
      statistic           = "Average"
      comparison_operator = "LessThanThreshold"
      threshold           = 0.99
      dimensions          = tomap({ StreamName = local.rendered_name })
      description         = "GetRecords calls on stream ${local.rendered_name} are failing. Check reader errors for throttling, expired shard iterators, KMS access (kms:Decrypt on the stream key, key enabled) and the stream status."
    }
  }

  consumer_alarm_catalog = {
    for name in keys(var.consumers) : "${name}_millis_behind_latest" => {
      metric_name         = "SubscribeToShardEvent.MillisBehindLatest"
      statistic           = "Maximum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_lag_threshold_ms
      dimensions          = tomap({ StreamName = local.rendered_name, ConsumerName = local.consumer_names[name] })
      description         = "Enhanced fan-out consumer ${local.consumer_names[name]} of stream ${local.rendered_name} is behind the tip of the stream by more than the threshold (milliseconds). Records expire after 24 hours. Check the consumer application for errors and processing time, and scale it."
    }
  }

  alarm_catalog = merge(local.stream_alarm_catalog, local.consumer_alarm_catalog)
  alarm_keys    = keys(local.alarm_catalog)

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.description
      namespace           = "AWS/Kinesis"
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      comparison_operator = alarm.comparison_operator
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 5
      treat_missing_data  = "notBreaching"
    } if !contains(var.alarms.disabled, key)
  } : {}
}
