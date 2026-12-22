locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # The .fifo suffix is appended once, last, and only for FIFO queues. The Name
  # tag keeps the name without it.
  dlq_name   = "${local.rendered_name}-dlq"
  queue_name = var.queue.fifo ? "${local.dlq_name}.fifo" : local.dlq_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.dlq_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  producer_arn_patterns = {
    sns         = "^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$"
    s3          = "^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$"
    eventbridge = "^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:rule/([A-Za-z0-9._-]{1,256}/)?[A-Za-z0-9._-]{1,64}$"
    iam_role    = "^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$"
  }

  # Producer type derived from the ARN; null when no pattern matches (rejected by
  # the producers validation).
  producer_types = {
    for key, arn in var.producers : key => one([
      for type, pattern in local.producer_arn_patterns : type if can(regex(pattern, arn))
    ])
  }

  producer_service_principals = {
    sns         = "sns.amazonaws.com"
    s3          = "s3.amazonaws.com"
    eventbridge = "events.amazonaws.com"
  }

  # One SendMessage statement per producer. SNS and EventBridge are scoped to the
  # account in their ARN; an S3 bucket ARN has no account, so S3 is scoped to the
  # caller's account.
  producer_statements = {
    for key, type in local.producer_types : "Producer${key}" => {
      principal_type       = type == "iam_role" ? "AWS" : "Service"
      principal_identifier = lookup(local.producer_service_principals, coalesce(type, "unmatched"), var.producers[key])
      conditions = contains(keys(local.producer_service_principals), coalesce(type, "unmatched")) ? [
        {
          test     = type == "s3" ? "ArnLike" : "ArnEquals"
          variable = "aws:SourceArn"
          values   = [var.producers[key]]
        },
        {
          test     = "StringEquals"
          variable = "aws:SourceAccount"
          values   = [type == "s3" ? data.aws_caller_identity.current.account_id : split(":", var.producers[key])[4]]
        },
      ] : []
    }
  }

  # Built with jsonencode, not aws_iam_policy_document, so the policy is the minified JSON that
  # AWS receives and measures against the 8192-byte quota, and unit tests see its real length
  # under mock_provider. Version is always set.
  queue_policy_document = {
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Principal = "*"
          Action    = "sqs:*"
          Resource  = aws_sqs_queue.this.arn
          Condition = {
            Bool = {
              "aws:SecureTransport" = "false"
            }
          }
        },
      ],
      [
        for sid, statement in local.producer_statements : merge(
          {
            Sid       = sid
            Effect    = "Allow"
            Principal = { (statement.principal_type) = statement.principal_identifier }
            Action    = "sqs:SendMessage"
            Resource  = aws_sqs_queue.this.arn
          },
          length(statement.conditions) == 0 ? {} : {
            Condition = { for condition in statement.conditions : condition.test => { (condition.variable) = one(condition.values) } }
          },
        )
      ],
      [
        for sid, statement in var.queue_policy_statements : merge(
          {
            Sid    = sid
            Effect = statement.effect
            Principal = {
              for type, identifiers in { for principal in statement.principals : principal.type => principal.identifiers... } :
              type => distinct(flatten(identifiers))
            }
            Action   = statement.actions
            Resource = aws_sqs_queue.this.arn
          },
          length(statement.conditions) == 0 ? {} : {
            Condition = {
              for test in distinct([for condition in statement.conditions : condition.test]) : test => {
                for variable, values in { for condition in statement.conditions : condition.variable => condition.values... if condition.test == test } :
                variable => distinct(flatten(values))
              }
            }
          },
        )
      ],
    )
  }

  queue_policy = jsonencode(local.queue_policy_document)

  alarm_thresholds = merge(
    {
      dlq_visible_messages   = 1
      dlq_oldest_message_age = floor(var.queue.message_retention_seconds / 2)
    },
    var.alarms.thresholds,
  )

  alarm_definitions = {
    dlq_visible_messages = {
      description         = "Messages are waiting in the dead-letter queue ${aws_sqs_queue.this.name}. A consumer of a source queue is failing. Find the cause in the consumer logs, fix it, then redrive the messages to the source queue with StartMessageMoveTask."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      dimensions          = { QueueName = aws_sqs_queue.this.name }
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_thresholds["dlq_visible_messages"]
      treat_missing_data  = "notBreaching"
    }
    dlq_oldest_message_age = {
      description         = "The oldest message in the dead-letter queue ${aws_sqs_queue.this.name} is near its retention limit and will be deleted when it expires. Redrive the messages with StartMessageMoveTask or process them before they expire."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateAgeOfOldestMessage"
      dimensions          = { QueueName = aws_sqs_queue.this.name }
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_thresholds["dlq_oldest_message_age"]
      treat_missing_data  = "notBreaching"
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
