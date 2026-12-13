locals {
  ##############################################################################
  # Naming and tags (docs/naming-and-tagging.md)
  ##############################################################################

  queue_name = "${var.application}-${var.environment}-${var.name}"
  dlq_name   = "${local.queue_name}-dlq"

  # Caller tags first, governance tags last, so a caller cannot overwrite them.
  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.queue_name
    ManagedBy   = "Terraform"
  })

  ##############################################################################
  # Encryption
  ##############################################################################

  # Null when kms.create = false (SQS-owned encryption). Otherwise exactly one exists: the created key (kms.key_id not set) or the existing
  # key, read through the data source so its postconditions run first.
  kms_key_arn = one(concat(module.kms[*].key_arn, data.aws_kms_key.existing[*].arn))

  # Limits a KMS permission to calls SQS makes on the caller's behalf.
  via_sqs = {
    StringEquals = {
      "kms:ViaService" = "sqs.${data.aws_region.current.region}.${data.aws_partition.current.dns_suffix}"
    }
  }

  ##############################################################################
  # Contracts
  ##############################################################################

  # The producer type is read from its ARN, so callers pass only ARNs. Must match the
  # validation in variables.tf.
  producer_patterns = {
    sns         = "^arn:[^:]+:sns:[^:]+:[0-9]{12}:[A-Za-z0-9_.-]+$"
    eventbridge = "^arn:[^:]+:events:[^:]+:[0-9]{12}:rule/.+$"
    s3          = "^arn:[^:]+:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$"
    iam_role    = "^arn:[^:]+:iam::[0-9]{12}:role/.+$"
  }
  producer_arns = {
    for type, pattern in local.producer_patterns : type => sort([for arn in values(var.producers) : arn if can(regex(pattern, arn))])
  }
  consumer_role_arns = sort(distinct(values(var.event_sources)))

  consumer_sqs_actions = [
    "sqs:ChangeMessageVisibility",
    "sqs:DeleteMessage",
    "sqs:GetQueueAttributes",
    "sqs:ReceiveMessage",
  ]

  # TLS-only statement for both queue policies (sqs.tf).
  deny_insecure_transport = {
    Sid    = "DenyInsecureTransport"
    Effect = "Deny"
    Principal = {
      AWS = "*"
    }
    Action = "sqs:*"
    Condition = {
      Bool = {
        "aws:SecureTransport" = "false"
      }
    }
  }

  ##############################################################################
  # Key policy grants for the security/kms module (kms.tf). A local, not inline,
  # so tests/unit.tftest.hcl can check it: tests cannot read child module resources.
  ##############################################################################

  kms_grants = concat(
    length(local.consumer_role_arns) > 0 ? [{
      sid            = "ConsumersDecryptViaSqs"
      aws_principals = local.consumer_role_arns
      actions        = ["kms:Decrypt"]
      condition      = local.via_sqs
    }] : [],
    length(local.producer_arns.iam_role) > 0 ? [{
      sid            = "ProducerRolesEncryptViaSqs"
      aws_principals = local.producer_arns.iam_role
      actions        = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition      = local.via_sqs
    }] : [],
    length(local.producer_arns.sns) > 0 ? [{
      sid                = "AllowSnsToSendToSqs"
      service_principals = ["sns.amazonaws.com"]
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }] : [],
    length(local.producer_arns.eventbridge) > 0 ? [{
      sid                = "AllowEventBridgeToSendToSqs"
      service_principals = ["events.amazonaws.com"]
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }] : [],
    length(local.producer_arns.s3) > 0 ? [{
      sid                = "AllowS3ToSendToSqs"
      service_principals = ["s3.amazonaws.com"]
      actions            = ["kms:Decrypt", "kms:GenerateDataKey"]
      condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }] : [],
  )

  ##############################################################################
  # Alarms (standard 3.1) for the monitoring/cloudwatch/alarm module (alarms.tf).
  # Keys are stable; renaming one recreates the alarm (breaking change). A local for the same
  # testing reason as kms_grants.
  ##############################################################################

  # Default thresholds. Override by key through var.alarms.thresholds.
  alarm_thresholds = merge(
    {
      # Any message in the DLQ is a consumer failure.
      dlq_visible_messages = 0
      # Seconds. AWS: set to 50% above the maximum expected processing time.
      # 900 s is a starting point; tune it per workload.
      queue_oldest_message_age = 900
    },
    var.alarms.thresholds,
  )

  # The alarm fires after evaluation_periods breaching 1-minute datapoints (N of N).
  alarm_definitions = {
    dlq_visible_messages = {
      enabled             = true
      description         = "Messages are in the dead-letter queue ${local.dlq_name}: a consumer failed to process them ${var.dlq.max_receive_count} times. Check the consumer's logs for the error, fix it, then redrive the DLQ to ${local.queue_name} (SQS console 'Start DLQ redrive' or StartMessageMoveTask). Messages expire from the DLQ based on their original enqueue time."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      dimensions          = { QueueName = local.dlq_name }
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanThreshold"
      # SQS stops publishing metrics for an inactive queue; no data is not a breach.
      treat_missing_data = "notBreaching"
    }
    queue_oldest_message_age = {
      enabled             = true
      description         = "The oldest message in ${local.queue_name} has waited at least ${local.alarm_thresholds["queue_oldest_message_age"]} seconds for 15 minutes. Consumers are too slow, stopped, or stuck on a poison message. Check consumer health and errors, scale consumers up, and confirm the DLQ is receiving poison messages."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateAgeOfOldestMessage"
      dimensions          = { QueueName = local.queue_name }
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 15
      datapoints_to_alarm = 15
      comparison_operator = "GreaterThanOrEqualToThreshold"
      treat_missing_data  = "notBreaching"
    }
  }

  # Module input: the enabled alarms, in the monitoring/cloudwatch/alarm shape.
  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = alarm.namespace
      metric_name         = alarm.metric_name
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      period              = alarm.period
      evaluation_periods  = alarm.evaluation_periods
      datapoints_to_alarm = alarm.datapoints_to_alarm
      threshold           = local.alarm_thresholds[key]
      comparison_operator = alarm.comparison_operator
      treat_missing_data  = alarm.treat_missing_data
    }
    if var.alarms.create && alarm.enabled && !contains(var.alarms.disabled, key)
  }
}
