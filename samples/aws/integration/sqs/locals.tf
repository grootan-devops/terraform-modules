locals {
  ##############################################################################
  # Naming and tags (docs/naming-and-tagging.md)
  ##############################################################################

  rendered_name = var.name != null && var.name != "" ? "${var.application}-${var.environment}-${var.name}" : "${var.application}-${var.environment}"

  is_fifo    = var.queue.fifo_queue
  queue_name = local.is_fifo ? "${local.rendered_name}.fifo" : local.rendered_name
  dlq_name   = local.is_fifo ? "${local.rendered_name}-dlq.fifo" : "${local.rendered_name}-dlq"
  kms_alias  = "alias/${local.rendered_name}-sqs"

  # Consumer tags first, governance tags last, so a caller cannot overwrite them.
  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  ##############################################################################
  # Environment-driven defaults (standard section 2). Each one is overridable.
  ##############################################################################

  is_prod = var.environment == "prod"

  environment_defaults = {
    dev = {
      kms_deletion_window_in_days = 7
      # SQS caps retention at 14 days, below the standard's 35-day prod backup
      # retention, and 8a.1 sets the DLQ to the 14-day maximum. dev may lower it.
      dlq_message_retention_seconds = 1209600
    }
    staging = {
      kms_deletion_window_in_days   = 7
      dlq_message_retention_seconds = 1209600
    }
    prod = {
      kms_deletion_window_in_days   = 30
      dlq_message_retention_seconds = 1209600
    }
  }

  kms_deletion_window_in_days   = coalesce(var.kms.deletion_window_in_days, local.environment_defaults[var.environment].kms_deletion_window_in_days)
  dlq_message_retention_seconds = coalesce(var.backup.dlq_message_retention_seconds, local.environment_defaults[var.environment].dlq_message_retention_seconds)

  sqs_max_retention_seconds = 1209600

  ##############################################################################
  # Switches
  ##############################################################################

  create_dlq          = var.create && var.dlq.create
  create_kms          = var.create && var.kms.mode == "create"
  lookup_existing_kms = var.create && var.kms.mode == "existing"

  ##############################################################################
  # Account context (read only when create = true)
  ##############################################################################

  account_id = one(data.aws_caller_identity.current[*].account_id)
  partition  = one(data.aws_partition.current[*].partition)
  dns_suffix = one(data.aws_partition.current[*].dns_suffix)
  region     = one(data.aws_region.current[*].region)

  # Guarded: a template with a null value fails even when the local is unused.
  sqs_via_service  = var.create ? "sqs.${local.region}.${local.dns_suffix}" : null

  queue_arn   = one(aws_sqs_queue.this[*].arn)
  dlq_arn     = one(aws_sqs_queue.dlq[*].arn)
  # Existing mode reads through the data source so its postconditions run first.
  kms_key_arn = local.create_kms ? one(module.kms[*].key_arn) : one(data.aws_kms_key.existing[*].arn)

  ##############################################################################
  # Contracts
  ##############################################################################

  sns_producer_arns         = sort([for p in values(var.producers) : p.arn if p.type == "sns"])
  eventbridge_producer_arns = sort([for p in values(var.producers) : p.arn if p.type == "eventbridge"])
  role_producer_arns        = sort([for p in values(var.producers) : p.arn if p.type == "iam_role"])
  consumer_role_arns        = sort(distinct([for c in values(var.event_sources) : c.role_arn]))

  consumer_sqs_actions = [
    "sqs:ChangeMessageVisibility",
    "sqs:DeleteMessage",
    "sqs:GetQueueAttributes",
    "sqs:ReceiveMessage",
  ]

  ##############################################################################
  # Queue policies. Built with jsonencode so "Version" is explicit: the provider
  # docs warn that aws_sqs_queue_policy can hang without "Version": "2012-10-17".
  ##############################################################################

  deny_insecure_transport = {
    Sid       = "DenyInsecureTransport"
    Effect    = "Deny"
    Principal = { AWS = "*" }
    Action    = "sqs:*"
    Condition = { Bool = { "aws:SecureTransport" = "false" } }
  }

  queue_policy = var.create ? jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [merge(local.deny_insecure_transport, { Resource = local.queue_arn })],
      length(local.sns_producer_arns) > 0 ? [{
        Sid       = "AllowSnsSendMessage"
        Effect    = "Allow"
        Principal = { Service = "sns.amazonaws.com" }
        Action    = "sqs:SendMessage"
        Resource  = local.queue_arn
        Condition = { ArnEquals = { "aws:SourceArn" = local.sns_producer_arns } }
      }] : [],
      length(local.eventbridge_producer_arns) > 0 ? [{
        Sid       = "AllowEventBridgeSendMessage"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = "sqs:SendMessage"
        Resource  = local.queue_arn
        Condition = { ArnEquals = { "aws:SourceArn" = local.eventbridge_producer_arns } }
      }] : [],
      length(local.role_producer_arns) > 0 ? [{
        Sid       = "AllowRoleSendMessage"
        Effect    = "Allow"
        Principal = { AWS = local.role_producer_arns }
        Action    = "sqs:SendMessage"
        Resource  = local.queue_arn
      }] : [],
      length(local.consumer_role_arns) > 0 ? [{
        Sid       = "AllowConsumers"
        Effect    = "Allow"
        Principal = { AWS = local.consumer_role_arns }
        Action    = local.consumer_sqs_actions
        Resource  = local.queue_arn
      }] : [],
    )
  }) : null

  dlq_policy = local.create_dlq ? jsonencode({
    Version   = "2012-10-17"
    Statement = [merge(local.deny_insecure_transport, { Resource = local.dlq_arn })]
  }) : null

  ##############################################################################
  # Consumer IAM policies (event_sources contract)
  ##############################################################################

  consumer_policies = var.create ? {
    for key, source in var.event_sources : key => jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Sid      = "ConsumeQueue"
          Effect   = "Allow"
          Action   = local.consumer_sqs_actions
          Resource = local.queue_arn
        },
        {
          Sid       = "DecryptQueueMessages"
          Effect    = "Allow"
          Action    = "kms:Decrypt"
          Resource  = local.kms_key_arn
          Condition = { StringEquals = { "kms:ViaService" = local.sqs_via_service } }
        },
      ]
    })
  } : {}

  consumer_attachments = { for key, source in var.event_sources : key => source if var.create && source.attach_policy }

  ##############################################################################
  # Alarms (standard 3.1). Keys are stable; never rename without a moved block.
  ##############################################################################

  # Default thresholds. Override by key through var.alarms.thresholds.
  alarm_threshold_defaults = {
    # Any message in the DLQ is a consumer failure.
    dlq_visible_messages = 0
    # Seconds. AWS: set to 50% above the maximum expected processing time.
    # 900 s is a starting point; tune it per workload.
    queue_oldest_message_age = 900
  }

  alarm_thresholds = merge(local.alarm_threshold_defaults, var.alarms.thresholds)

  alarm_actions = var.alarms.sns_topic_arn != null ? [var.alarms.sns_topic_arn] : []

  alarm_definitions = {
    dlq_visible_messages = {
      enabled             = local.create_dlq
      queue_name          = local.dlq_name
      metric_name         = "ApproximateNumberOfMessagesVisible"
      comparison_operator = "GreaterThanThreshold"
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      description         = "Messages are in the dead-letter queue ${local.dlq_name}: a consumer failed to process them ${var.dlq.max_receive_count} times. Check the consumer's logs for the error, fix it, then redrive the DLQ to ${local.queue_name} (SQS console 'Start DLQ redrive' or StartMessageMoveTask). Messages expire from the DLQ based on their original enqueue time."
    }
    queue_oldest_message_age = {
      enabled             = true
      queue_name          = local.queue_name
      metric_name         = "ApproximateAgeOfOldestMessage"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      evaluation_periods  = 15
      datapoints_to_alarm = 15
      description         = "The oldest message in ${local.queue_name} has waited at least ${local.alarm_thresholds["queue_oldest_message_age"]} seconds for 15 minutes. Consumers are too slow, stopped, or stuck on a poison message. Check consumer health and errors, scale consumers up, and confirm the DLQ is receiving poison messages."
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => alarm
    if var.create && var.alarms.create && alarm.enabled && !contains(var.alarms.disabled, key)
  }

  ##############################################################################
  # Module inputs: KMS grants (security/kms) and alarms (monitoring/cloudwatch-alarm)
  ##############################################################################

  kms_grants = concat(
    length(local.consumer_role_arns) > 0 ? [{
      sid            = "ConsumersDecryptViaSqs"
      aws_principals = local.consumer_role_arns
      actions        = ["kms:Decrypt"]
      condition      = { StringEquals = { "kms:ViaService" = local.sqs_via_service } }
    }] : [],
    length(local.role_producer_arns) > 0 ? [{
      sid            = "ProducerRolesEncryptViaSqs"
      aws_principals = local.role_producer_arns
      actions        = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition      = { StringEquals = { "kms:ViaService" = local.sqs_via_service } }
    }] : [],
    length(local.sns_producer_arns) > 0 ? [{
      sid                = "AllowSnsToSendToSqs"
      service_principals = ["sns.amazonaws.com"]
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition          = { StringEquals = { "aws:SourceAccount" = local.account_id } }
    }] : [],
    length(local.eventbridge_producer_arns) > 0 ? [{
      sid                = "AllowEventBridgeToSendToSqs"
      service_principals = ["events.amazonaws.com"]
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
    }] : [],
  )

  alarm_module_inputs = {
    for key, alarm in local.alarms : key => {
      description         = alarm.description
      namespace           = "AWS/SQS"
      metric_name         = alarm.metric_name
      dimensions          = { QueueName = alarm.queue_name }
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      threshold           = local.alarm_thresholds[key]
      comparison_operator = alarm.comparison_operator
      # SQS stops publishing metrics for an inactive queue; no data is not a breach.
      treat_missing_data = "notBreaching"
    }
  }
}
