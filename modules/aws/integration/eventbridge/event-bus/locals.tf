locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })

  bus_arn           = var.existing_bus == null ? aws_eventbridgev2_event_bus.this[0].arn : var.existing_bus.arn
  retention_in_days = var.retention_in_days == null ? 1 : var.retention_in_days
  role_arn          = var.role == null ? one(module.delivery_role[*].arn) : var.role.arn

  access_actions = {
    publish       = ["events:PutEvents", "events:PutRawEvents"]
    subscribe     = ["events:CreateSubscriber", "events:UpdateSubscriber"]
    event_sources = ["events:CreateEventSource", "events:UpdateEventSource"]
  }

  policy_statements = concat(
    [
      for key, share in var.shared_with : merge(
        {
          Sid       = "Share${key}"
          Effect    = "Allow"
          Principal = { AWS = startswith(share.principal, "o-") ? "*" : "arn:${data.aws_partition.current.partition}:iam::${share.principal}:root" }
          Action    = concat(["events:DescribeEventBus"], flatten([for access in sort(share.access) : local.access_actions[access]]))
          Resource  = local.bus_arn
        },
        { for key, organization in { Condition = share.principal } : key => { StringEquals = { "aws:PrincipalOrgID" = organization } } if startswith(organization, "o-") },
      )
    ],
    [
      for sid, statement in var.policy_statements : merge(
        {
          Sid       = sid
          Effect    = statement.effect
          Principal = { AWS = contains(statement.principals, "*") ? ["*"] : statement.principals }
          Action    = statement.actions
          Resource  = local.bus_arn
        },
        { for key, conditions in { Condition = statement.conditions } : key => {
          for test in distinct(conditions[*].test) : test => { for condition in conditions : condition.variable => condition.values if condition.test == test }
        } if length(conditions) > 0 },
      )
    ],
  )

  target_types = {
    for label, subscriber in var.subscribers : label => split(":", subscriber.target_arn)[2] == "events" ? split("/", split(":", subscriber.target_arn)[5])[0] : split(":", subscriber.target_arn)[2]
  }

  target_actions = {
    sqs             = ["sqs:SendMessage"]
    sns             = ["sns:Publish"]
    lambda          = ["lambda:InvokeFunction"]
    kinesis         = ["kinesis:PutRecords"]
    firehose        = ["firehose:PutRecordBatch"]
    states          = ["states:StartExecution"]
    execute-api     = ["execute-api:Invoke"]
    api-destination = ["events:InvokeApiDestination"]
    event-bus       = ["events:PutEvents"]
    event-busv2     = ["events:PutEvents", "events:PutRawEvents"]
    aws-sdk         = []
  }

  parameter_blocks = {
    sqs             = "SqsParameters"
    sns             = "SnsParameters"
    lambda          = "LambdaParameters"
    kinesis         = "KinesisParameters"
    states          = "StepFunctionsParameters"
    execute-api     = "HttpParameters"
    api-destination = "HttpParameters"
    aws-sdk         = "UniversalTargetParameters"
  }

  max_batch_sizes = {
    sqs             = 10
    sns             = 10
    event-bus       = 10
    lambda          = 100
    states          = 100
    event-busv2     = 100
    kinesis         = 500
    firehose        = 500
    execute-api     = 1
    api-destination = 1
    aws-sdk         = 1
  }

  target_parameters = {
    for label, subscriber in var.subscribers : label => {
      for name, value in {
        MessageGroupId           = subscriber.message_group_id
        MessageDeduplicationId   = subscriber.message_deduplication_id
        MessageAttributes        = length(subscriber.message_attributes) > 0 ? { for key, text in subscriber.message_attributes : key => { DataType = "String", StringValue = text } } : null
        PartitionKey             = subscriber.partition_key
        InvocationType           = contains(["lambda", "states"], local.target_types[label]) ? (subscriber.wait_for_result ? "REQUEST_RESPONSE" : "EVENT") : null
        InvocationTimeoutSeconds = subscriber.timeout_seconds == null ? null : tostring(subscriber.timeout_seconds)
        PathParameterValues      = try(length(subscriber.http.path_values) > 0 ? subscriber.http.path_values : null, null)
        HeaderParameters         = try(length(subscriber.http.headers) > 0 ? subscriber.http.headers : null, null)
        QueryStringParameters    = try(length(subscriber.http.query) > 0 ? subscriber.http.query : null, null)
        Input                    = try(subscriber.api_call.input, null)
      } : name => value if value != null
    }
  }

  subscribers = {
    for label, subscriber in var.subscribers : label => merge(
      {
        Name             = "${local.rendered_name}-${label}"
        EventBusArn      = local.bus_arn
        Type             = subscriber.fifo ? "FIFO" : "UNORDERED"
        State            = subscriber.paused ? "STOPPED" : "RUNNING"
        StartingPosition = subscriber.replay == null ? "LATEST" : "POINT_IN_TIME"
        Tags             = [for key, value in merge(local.tags, { Name = "${local.rendered_name}-${label}" }) : { Key = key, Value = value }]

        InvokeConfiguration = merge(
          { TargetArn = subscriber.target_arn, RoleArn = local.role_arn },
          { for block in [lookup(local.parameter_blocks, local.target_types[label], "None")] : block => local.target_parameters[label] if length(local.target_parameters[label]) > 0 },
        )

        BatchConfiguration = {
          MaxBatchSize            = coalesce(subscriber.batch_size, contains(["lambda", "states"], local.target_types[label]) ? 10 : local.max_batch_sizes[local.target_types[label]])
          MaxBatchWindowInSeconds = subscriber.batch_window_seconds
        }

        RetryPolicy = {
          MaxRetryAttempts     = subscriber.retry.max_attempts
          MaxEventAgeInSeconds = subscriber.retry.max_age_seconds
          RetryStrategy        = "ALL"
        }

        OnFailureConfiguration = { for key, arn in { Arn = try(subscriber.dead_letter_queue.arn, null) } : key => arn if arn != null }

        LogConfiguration = {
          Level          = contains(local.logged_subscribers, label) ? var.subscriber_logs.level : "OFF"
          IncludePayload = contains(local.logged_subscribers, label) ? var.subscriber_logs.include_payload : "ON_ERROR_ONLY"
        }
      },
      { for key, text in { Description = subscriber.description } : key => text if text != null },
      { for key, filters in { FilterConfiguration = subscriber.filters } : key => {
        Filters = [
          for scope, pattern in { DATA = filters.data, METADATA = filters.metadata, SYSTEM_METADATA = filters.system_metadata } : { Scope = scope, Pattern = pattern } if pattern != null
        ]
      } if filters != null },
      { for key, transform in { Transformer = subscriber.transform } : key => merge(
        { Type = startswith(transform, "{%") ? "JSONATA" : transform },
        { for name, expression in { JsonataConfiguration = transform } : name => { Expression = expression } if startswith(expression, "{%") },
      ) if local.target_types[label] != "aws-sdk" },
      { for key, replay in { PointInTimeConfiguration = subscriber.replay } : key => {
        for name, value in {
          PointType     = replay.from == null ? "HORIZON" : "TIMESTAMP"
          StartingPoint = replay.from
          EndPoint      = replay.until
        } : name => value if value != null
      } if replay != null },
    )
  }

  delivery_rights = concat(
    flatten([
      for label, subscriber in var.subscribers : [
        for action in local.target_types[label] == "states" && subscriber.wait_for_result ? ["states:StartSyncExecution"] : local.target_actions[local.target_types[label]] : { action = action, resource = subscriber.target_arn }
      ]
    ]),
    [for subscriber in values(var.subscribers) : { action = "sqs:SendMessage", resource = subscriber.dead_letter_queue.arn } if subscriber.dead_letter_queue != null],
    flatten([for arn in values(var.target_kms_key_arns) : [for action in ["kms:Decrypt", "kms:GenerateDataKey"] : { action = action, resource = arn }]]),
  )

  delivery_statements = concat(
    [for action, resources in { for right in local.delivery_rights : right.action => right.resource... } : { Effect = "Allow", Action = action, Resource = distinct(resources) }],
    flatten([
      for subscriber in values(var.subscribers) : [
        for permission in values(try(subscriber.api_call.permissions, {})) : { Effect = "Allow", Action = permission.actions, Resource = permission.resources }
      ]
    ]),
  )

  logged_subscribers = var.subscriber_logs.create ? setsubtract(keys(var.subscribers), var.subscriber_logs.disabled) : toset([])

  publisher_statements = concat(
    [{ Sid = "Publish", Effect = "Allow", Action = ["events:DescribeEventBus", "events:PutEvents", "events:PutRawEvents"], Resource = local.bus_arn }],
    [
      for key in data.aws_kms_key.this[*].arn : {
        Sid      = "UseKey"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = key
        Condition = {
          StringEquals = {
            "kms:ViaService"                                   = "events.${data.aws_region.current.region}.amazonaws.com"
            "kms:EncryptionContext:aws:events:event-busv2:arn" = local.bus_arn
          }
        }
      } if var.existing_bus == null
    ],
  )

  bus_metrics = {
    publish_throttled = {
      metric_name = "PublishEventsApproximateThrottledCallCount"
      description = "AWS throttles calls that publish to ${local.rendered_name}. Publish larger batches, retry with a growing pause, and look at the quotas of EventBridge."
    }

    publish_failed = {
      metric_name = "PublishEventsFailedEntriesCount"
      description = "${local.rendered_name} refuses events inside accepted calls. The publisher must read ErrorCode of each entry and send it again."
    }
  }

  subscriber_metrics = {
    dropped = {
      metric_name = "EventsDropped"
      statistic   = "Sum"
      description = "Events are lost: the retries ended and there is no dead-letter queue. Set dead_letter_queue, fix the target, and read the events again with replay."
    }

    dead_letters = {
      metric_name = "OnFailureDestinationDelivered"
      statistic   = "Sum"
      description = "Events did not reach the target and are in the dead-letter queue. Read errorCode there, fix the target, and read the events again with replay."
    }

    dead_letters_failed = {
      metric_name = "OnFailureDestinationFailed"
      statistic   = "Sum"
      description = "Failed events did not reach the dead-letter queue and are lost. Check the queue, its KMS key and the delivery role."
    }

    backlog_age = {
      metric_name = "ApproximateBacklogAge"
      statistic   = "Maximum"
      description = "The oldest event waits longer than you allow, in milliseconds. Check whether the target is slow or fails, before the retention of the bus ends."
    }
  }

  all_alarms = merge(
    {
      for key, metric in local.bus_metrics : key => merge(metric, { statistic = "Sum", threshold = lookup(var.alarms.thresholds, key, 0), dimensions = { EventBus = local.rendered_name } }) if var.existing_bus == null
    },
    merge([
      for label in keys(var.subscribers) : {
        for key, metric in local.subscriber_metrics : "${label}_${key}" => merge(metric, {
          threshold = lookup(var.alarms.thresholds, "${label}_${key}", key == "backlog_age" ? null : 0)
          dimensions = {
            EventBus   = replace(local.bus_arn, "/^[^/]*//", "")
            Subscriber = replace(aws_cloudcontrolapi_resource.subscriber[label].id, "/^[^/]*//", "")
          }
        })
      }
    ]...),
  )

  alarms = {
    for key, alarm in local.all_alarms : key => {
      description         = alarm.description
      namespace           = "AWS/EventsV2"
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = alarm.threshold
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (!endswith(key, "_backlog_age") || contains(keys(var.alarms.thresholds), key))
  }
}
