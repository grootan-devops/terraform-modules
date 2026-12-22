locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # SQS requires an explicit FIFO name to end in .fifo, and the suffix counts toward the
  # 80-character limit. It is appended once, here, and never to the Name tag.
  queue_name = var.queue.fifo ? "${local.rendered_name}.fifo" : local.rendered_name

  # The producer type comes from the ARN service field; variables.tf has already checked
  # the full ARN, so "unknown" appears only while a validation error is being reported.
  producer_types = {
    for key, arn in var.producers : key => lookup(
      {
        sns    = "sns"
        s3     = "s3"
        events = "eventbridge"
        iam    = "iam_role"
      },
      try(split(":", arn)[2], ""),
      "unknown",
    )
  }

  producer_service_principals = {
    sns         = "sns.amazonaws.com"
    s3          = "s3.amazonaws.com"
    eventbridge = "events.amazonaws.com"
  }

  consumer_actions = [
    "sqs:ChangeMessageVisibility",
    "sqs:DeleteMessage",
    "sqs:GetQueueAttributes",
    "sqs:ReceiveMessage",
  ]

  # Built with jsonencode rather than aws_iam_policy_document so the rendered policy is
  # plain data that unit tests can inspect under mock_provider. Version is always set,
  # because a queue policy without it can hang create or update.
  queue_policy = jsonencode({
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
        for key, arn in var.producers : {
          Sid    = "Producer${key}"
          Effect = "Allow"
          Principal = {
            Service = lookup(local.producer_service_principals, local.producer_types[key], "unknown")
          }
          Action   = ["sqs:SendMessage"]
          Resource = aws_sqs_queue.this.arn
          Condition = {
            (local.producer_types[key] == "s3" ? "ArnLike" : "ArnEquals") = {
              "aws:SourceArn" = arn
            }
            # S3 bucket ARNs carry no account, so S3 is scoped to the caller's account.
            StringEquals = {
              "aws:SourceAccount" = local.producer_types[key] == "s3" ? data.aws_caller_identity.current.account_id : try(split(":", arn)[4], "")
            }
          }
        } if local.producer_types[key] != "iam_role"
      ],
      [
        for key, arn in var.producers : {
          Sid    = "Producer${key}"
          Effect = "Allow"
          Principal = {
            AWS = arn
          }
          Action   = ["sqs:SendMessage"]
          Resource = aws_sqs_queue.this.arn
        } if local.producer_types[key] == "iam_role"
      ],
      # One statement over all roles, so the plan never filters on a role ARN that may be unknown.
      [
        for roles in [values(var.event_sources)] : {
          Sid    = "ConsumerRoles"
          Effect = "Allow"
          Principal = {
            AWS = roles
          }
          Action   = local.consumer_actions
          Resource = aws_sqs_queue.this.arn
        } if length(roles) > 0
      ],
      [
        for key, statement in var.queue_policy_statements : merge(
          {
            Sid    = key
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
  })

  consumer_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ConsumeQueueMessages"
        Effect   = "Allow"
        Action   = local.consumer_actions
        Resource = aws_sqs_queue.this.arn
      },
      {
        Sid      = "DecryptQueueMessages"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = data.aws_kms_key.this.arn
      },
    ]
  })

  redrive_policy = jsonencode({
    deadLetterTargetArn = var.dead_letter_queue_arn
    maxReceiveCount     = var.max_receive_count
  })

  oldest_message_age_threshold = lookup(var.alarms.thresholds, "queue_oldest_message_age", floor(var.queue.message_retention_seconds / 2))

  alarm_definitions = {
    queue_oldest_message_age = {
      description = "The oldest message in SQS queue ${local.queue_name} has waited at least ${local.oldest_message_age_threshold} seconds; messages are deleted after ${var.queue.message_retention_seconds} seconds. Check that the consumers are running, not failing or throttled, and scaled for the load."
      namespace   = "AWS/SQS"
      metric_name = "ApproximateAgeOfOldestMessage"
      dimensions = {
        QueueName = aws_sqs_queue.this.name
      }
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.oldest_message_age_threshold
      # The metric is reported only while the queue holds a message.
      treat_missing_data = "notBreaching"
    }
  }

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
