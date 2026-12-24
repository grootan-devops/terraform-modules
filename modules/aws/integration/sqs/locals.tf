locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  suffix        = var.fifo ? ".fifo" : ""

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  deduplication_scope               = var.fifo ? coalesce(var.deduplication_scope, "queue") : null
  fifo_throughput_limit             = var.fifo ? coalesce(var.fifo_throughput_limit, "perQueue") : null
  kms_data_key_reuse_period_seconds = var.encryption == "customer_key" ? coalesce(var.kms_data_key_reuse_period_seconds, 300) : null

  own_dead_letter_queue = var.dead_letter_queue.create && var.dead_letter_queue.existing == null

  access = {
    consumer = {
      sid         = "Receive"
      actions     = ["sqs:ChangeMessageVisibility", "sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ReceiveMessage"]
      key_actions = ["kms:Decrypt"]
    }

    producer = {
      sid         = "Send"
      actions     = ["sqs:GetQueueUrl", "sqs:SendMessage"]
      key_actions = ["kms:Decrypt", "kms:GenerateDataKey"]
    }
  }

  access_policy_json = {
    for level, access in local.access : level => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "${access.sid}Messages"
          Effect   = "Allow"
          Action   = access.actions
          Resource = aws_sqs_queue.this.arn
        }],
        [
          for encryption in [var.encryption] : {
            Sid      = "KeyTo${access.sid}"
            Effect   = "Allow"
            Action   = access.key_actions
            Resource = var.kms_key_arn
          } if encryption == "customer_key"
        ],
      )
    })
  }

  producers_by_service = {
    for arn in values(var.producers) : split(":", arn)[2] => arn...
  }

  deny_without_tls = {
    Sid       = "DenyWithoutTls"
    Effect    = "Deny"
    Principal = { AWS = "*" }
    Action    = "sqs:*"
    Condition = { Bool = { "aws:SecureTransport" = "false" } }
  }

  queue_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [merge(local.deny_without_tls, { Resource = aws_sqs_queue.this.arn })],
      [
        for service, arns in local.producers_by_service : merge(
          {
            Sid      = "Producer${title(service)}"
            Effect   = "Allow"
            Resource = aws_sqs_queue.this.arn
            Action   = service == "iam" ? local.access.producer.actions : ["sqs:SendMessage"]
            Principal = {
              (service == "iam" ? "AWS" : "Service") = service == "iam" ? sort(distinct(arns)) : ["${service}.amazonaws.com"]
            }
          },
          service == "iam" ? {} : {
            Condition = merge(
              { ArnLike = { "aws:SourceArn" = sort(distinct(arns)) } },
              service == "s3" ? { StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id } } : {},
            )
          },
        )
      ],
      [
        for arns in [values(var.consumers)] : {
          Sid       = "Consumers"
          Effect    = "Allow"
          Principal = { AWS = sort(distinct(arns)) }
          Action    = local.access.consumer.actions
          Resource  = aws_sqs_queue.this.arn
        } if length(arns) > 0
      ],
      [
        for label, statement in var.policy_statements : merge(
          {
            Sid      = label
            Effect   = statement.effect
            Action   = statement.actions
            Resource = aws_sqs_queue.this.arn
            Principal = {
              for type, names in { AWS = statement.aws_principals, Service = statement.service_principals } : type => names if length(names) > 0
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

  policy_principals = length(flatten([for statement in jsondecode(local.queue_policy).Statement : values(statement.Principal)]))
  policy_conditions = length(flatten([for statement in jsondecode(local.queue_policy).Statement : [for variables in values(try(statement.Condition, {})) : keys(variables)]]))

  thresholds = merge(
    { dead_letter_messages = 1, oldest_message_age = max(1, floor(var.message_retention_seconds / 2)) },
    var.alarms.thresholds,
  )

  possible_alarms = {
    dead_letter_messages = {
      queue       = "${local.rendered_name}-dlq${local.suffix}"
      metric_name = "ApproximateNumberOfMessagesVisible"
      description = "Messages failed ${var.dead_letter_queue.max_receive_count} times and are in the dead-letter queue. Find the error in the logs of the consumer, fix it, then move them back with a dead-letter queue redrive."
      enabled     = local.own_dead_letter_queue
    }

    oldest_message_age = {
      queue       = "${local.rendered_name}${local.suffix}"
      metric_name = "ApproximateAgeOfOldestMessage"
      description = "The oldest message waits too long. After ${var.message_retention_seconds} seconds AWS deletes it. Check that the consumers run without errors, and add more of them."
      enabled     = true
    }

    backlog = {
      queue       = "${local.rendered_name}${local.suffix}"
      metric_name = "ApproximateNumberOfMessagesVisible"
      description = "More messages wait than you expect. Check that the consumers run without errors, and add more of them."
      enabled     = contains(keys(var.alarms.thresholds), "backlog")
    }
  }

  alarms = {
    for key, alarm in local.possible_alarms : key => {
      description         = alarm.description
      namespace           = "AWS/SQS"
      metric_name         = alarm.metric_name
      dimensions          = { QueueName = alarm.queue }
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.thresholds[key]
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && alarm.enabled && !contains(var.alarms.disabled, key)
  }
}
