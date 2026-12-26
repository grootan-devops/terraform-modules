locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  topic_name    = var.fifo.enabled ? "${local.rendered_name}.fifo" : local.rendered_name
  topic_arn     = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:${local.topic_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  arn_protocols = ["firehose", "lambda", "sqs"]

  endpoint_patterns = {
    email      = "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$"
    email-json = "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$"
    firehose   = "^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]{1,64}$"
    https      = "^https://[^\\s@]+$"
    lambda     = "^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$"
    sms        = "^\\+[1-9][0-9]{6,14}$"
    sqs        = "^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$"
  }

  publisher_pattern = "^arn:aws[a-z-]*:(s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]|cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+|backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_.-]{2,50}|cloudtrail:[a-z0-9-]+:[0-9]{12}:trail/.+|rds:[a-z0-9-]+:[0-9]{12}:[a-z-]+:.+|ses:[a-z0-9-]+:[0-9]{12}:(configuration-set|identity)/.+|budgets::[0-9]{12}:.+)$"

  raw_content_types = [
    "application/atom+xml", "application/json", "application/octet-stream", "application/soap+xml", "application/x-www-form-urlencoded",
    "application/xhtml+xml", "application/xml", "text/css", "text/csv", "text/html", "text/plain", "text/xml",
  ]

  alarm_keys = ["invalid_attributes", "invalid_message_body", "messages_published", "notifications_failed", "redrive_failed", "redriven_to_dlq"]

  lambda_subscriptions = { for label, subscription in var.subscriptions : label => subscription if subscription.protocol == "lambda" }

  statement_ids = {
    for label in keys(local.lambda_subscriptions) :
    label => length("${local.rendered_name}-sns-${label}") <= 100 ? "${local.rendered_name}-sns-${label}" : "${substr("${local.rendered_name}-sns-${label}", 0, 91)}-${substr(md5("${local.rendered_name}-sns-${label}"), 0, 8)}"
  }

  create_firehose_role = var.firehose_role.role == null && anytrue([for subscription in values(var.subscriptions) : subscription.protocol == "firehose"])
  firehose_role_arn    = var.firehose_role.role == null ? one(module.firehose_role[*].arn) : var.firehose_role.role.arn

  firehose_statements = {
    PutRecords = {
      actions   = ["firehose:DescribeDeliveryStream", "firehose:ListDeliveryStreams", "firehose:ListTagsForDeliveryStream", "firehose:PutRecord", "firehose:PutRecordBatch"]
      resources = [for subscription in values(var.subscriptions) : subscription.endpoint_arn if subscription.protocol == "firehose"]
    }
  }

  topic_delivery_policy = var.https_delivery == null ? null : jsonencode({
    http = merge(
      {
        defaultHealthyRetryPolicy = {
          numRetries         = var.https_delivery.retries
          numNoDelayRetries  = var.https_delivery.no_delay_retries
          numMinDelayRetries = var.https_delivery.min_delay_retries
          numMaxDelayRetries = var.https_delivery.max_delay_retries
          minDelayTarget     = var.https_delivery.min_delay_seconds
          maxDelayTarget     = var.https_delivery.max_delay_seconds
          backoffFunction    = var.https_delivery.backoff
        }
        disableSubscriptionOverrides = !var.https_delivery.allow_overrides
      },
      var.https_delivery.max_per_second == null ? {} : { defaultThrottlePolicy = { maxReceivesPerSecond = var.https_delivery.max_per_second } },
      var.https_delivery.content_type == null ? {} : { defaultRequestPolicy = { headerContentType = var.https_delivery.content_type } },
    )
  })

  subscription_delivery_policies = {
    for label, subscription in var.subscriptions : label => subscription.https_delivery == null ? null : jsonencode(merge(
      {
        healthyRetryPolicy = {
          numRetries         = subscription.https_delivery.retries
          numNoDelayRetries  = subscription.https_delivery.no_delay_retries
          numMinDelayRetries = subscription.https_delivery.min_delay_retries
          numMaxDelayRetries = subscription.https_delivery.max_delay_retries
          minDelayTarget     = subscription.https_delivery.min_delay_seconds
          maxDelayTarget     = subscription.https_delivery.max_delay_seconds
          backoffFunction    = subscription.https_delivery.backoff
        }
      },
      subscription.https_delivery.max_per_second == null ? {} : { throttlePolicy = { maxReceivesPerSecond = subscription.https_delivery.max_per_second } },
      subscription.https_delivery.content_type == null ? {} : { requestPolicy = { headerContentType = subscription.https_delivery.content_type } },
    ))
  }

  replay_policies = {
    for label, subscription in var.subscriptions : label => subscription.replay == null ? null : jsonencode(merge(
      { PointType = "Timestamp", StartingPoint = subscription.replay.from },
      subscription.replay.to == null ? {} : { EndingPoint = subscription.replay.to },
    ))
  }

  log_group_name = "sns/${terraform_data.location.output.region}/${terraform_data.location.output.account_id}/${local.topic_name}"

  log_group_names = var.delivery_logs.create ? {
    success = local.log_group_name
    failure = "${local.log_group_name}/Failure"
  } : {}

  delivery_log_statements = {
    WriteLogs = {
      actions = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      resources = flatten([
        for name in values(local.log_group_names) :
        [for end in ["", ":*"] : "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:${name}${end}"]
      ])
    }
  }

  delivery_log_role_arn = var.delivery_logs.role == null ? one(module.delivery_log_role[*].arn) : var.delivery_logs.role.arn

  log_role_arns = {
    for type in ["firehose", "https", "lambda", "sqs"] : type => var.delivery_logs.create && contains(var.delivery_logs.types, type) ? local.delivery_log_role_arn : null
  }

  log_sample_rates = {
    for type in ["firehose", "https", "lambda", "sqs"] : type => var.delivery_logs.create && contains(var.delivery_logs.types, type) ? var.delivery_logs.success_sample_rate : null
  }

  publisher_types = { for label, arn in var.publishers : label => split(":", arn)[2] }

  publisher_principals = {
    backup     = "backup.amazonaws.com"
    budgets    = "budgets.amazonaws.com"
    cloudtrail = "cloudtrail.amazonaws.com"
    cloudwatch = "cloudwatch.amazonaws.com"
    rds        = "events.rds.amazonaws.com"
    s3         = "s3.amazonaws.com"
    ses        = "ses.amazonaws.com"
  }

  publisher_conditions = {
    for label, arn in var.publishers : label => merge(
      contains(["backup"], local.publisher_types[label]) || !can(regex("^[[:ascii:]]+$", arn)) ? {} : { ArnLike = { "aws:SourceArn" = arn } },
      contains(["backup", "cloudtrail"], local.publisher_types[label]) ? {} : { StringEquals = { "aws:SourceAccount" = local.publisher_types[label] == "s3" ? data.aws_caller_identity.current.account_id : split(":", arn)[4] } },
    )
  }

  topic_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = ["SNS:AddPermission", "SNS:DeleteTopic", "SNS:GetTopicAttributes", "SNS:ListSubscriptionsByTopic", "SNS:Publish", "SNS:RemovePermission", "SNS:SetTopicAttributes", "SNS:Subscribe"]
        Resource  = aws_sns_topic.this.arn
        Condition = { Bool = { "aws:SecureTransport" = "false" } }
      }],
      [
        for label in keys(var.publishers) : merge(
          {
            Sid       = "Publisher${title(label)}"
            Effect    = "Allow"
            Principal = { Service = local.publisher_principals[local.publisher_types[label]] }
            Action    = "SNS:Publish"
            Resource  = aws_sns_topic.this.arn
          },
          length(local.publisher_conditions[label]) == 0 ? {} : { Condition = local.publisher_conditions[label] },
        )
      ],
      [
        for sid, statement in var.policy_statements : merge(
          {
            Sid      = sid
            Effect   = "Allow"
            Action   = statement.actions
            Resource = aws_sns_topic.this.arn
            Principal = {
              for type, principals in { AWS = statement.aws_principals, Service = statement.service_principals } : type => principals if length(principals) > 0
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

  publisher_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "SendMessages"
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = [aws_sns_topic.this.arn]
      }],
      var.encryption == "aws_key" ? [] : [{
        Sid      = "UseKeyToSend"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = [var.kms_key_arn]
      }],
    )
  })

  alarm_defaults = {
    notifications_failed = {
      metric_name = "NumberOfNotificationsFailed"
      threshold   = 1
      description = "SNS could not deliver messages of ${local.topic_name}. Check that the queue, function, stream or address still exists, its policy and its KMS key, then look in the delivery logs."
    }

    redriven_to_dlq = {
      metric_name = "NumberOfNotificationsRedrivenToDlq"
      threshold   = 1
      description = "Messages of ${local.topic_name} went to a dead-letter queue. Repair the subscriber, then send the messages from that queue again."
    }

    redrive_failed = {
      metric_name = "NumberOfNotificationsFailedToRedriveToDlq"
      threshold   = 1
      description = "Messages of ${local.topic_name} are lost, because SNS could not write to the dead-letter queue. Check the policy and the KMS key of that queue."
    }

    invalid_attributes = {
      metric_name = "NumberOfNotificationsFilteredOut-InvalidAttributes"
      threshold   = 1
      description = "A filter of ${local.topic_name} dropped messages because their attributes are not valid. Repair the app that sends them."
    }

    invalid_message_body = {
      metric_name = "NumberOfNotificationsFilteredOut-InvalidMessageBody"
      threshold   = 1
      description = "A filter of ${local.topic_name} dropped messages because their body is not valid JSON. Repair the app that sends them."
    }

    messages_published = {
      metric_name = "NumberOfMessagesPublished"
      threshold   = null
      description = "${local.topic_name} got more messages than normal. Look for an app that sends too often."
    }
  }

  alarms = {
    for key, alarm in local.alarm_defaults : key => {
      description         = alarm.description
      namespace           = "AWS/SNS"
      metric_name         = alarm.metric_name
      dimensions          = { TopicName = local.topic_name }
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 300
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
