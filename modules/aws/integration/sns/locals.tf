locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # AWS requires the .fifo suffix on a FIFO topic name; it is not a caller choice.
  topic_name = var.fifo.enabled ? "${local.rendered_name}.fifo" : local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id

  # The ARN the topic will have, known at plan time, for the alarm loop check.
  topic_arn = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${local.account_id}:${local.topic_name}"

  # Third ARN field: s3, cloudwatch, backup, sqs or lambda. Validated in variables.tf.
  publisher_types        = { for key, arn in var.publishers : key => split(":", arn)[2] }
  subscription_protocols = { for key, subscription in var.subscriptions : key => split(":", subscription.endpoint_arn)[2] }

  # Subscriber, DLQ, CloudWatch and Backup publisher ARNs outside this partition, account or Region (P1).
  # S3 bucket ARNs carry no account or Region.
  foreign_arns = [
    for arn in concat(
      [for subscription in values(var.subscriptions) : subscription.endpoint_arn],
      [for subscription in values(var.subscriptions) : subscription.dead_letter_queue_arn if subscription.dead_letter_queue_arn != null],
      [for key, arn in var.publishers : arn if local.publisher_types[key] != "s3"],
    ) : arn
    if split(":", arn)[1] != data.aws_partition.current.partition || split(":", arn)[3] != data.aws_region.current.region || split(":", arn)[4] != local.account_id
  ]

  publisher_principals = {
    s3         = "s3.amazonaws.com"
    cloudwatch = "cloudwatch.amazonaws.com"
    backup     = "backup.amazonaws.com"
  }

  # Condition keys per publisher, from the AWS page cited in the README: S3 ArnEquals and
  # SourceAccount; CloudWatch ArnLike and SourceAccount (SourceAccount only for an alarm ARN with
  # non-ASCII characters); Backup none.
  publisher_condition_tests = {
    for key, arn in var.publishers : key => (
      local.publisher_types[key] == "s3" ? ["ArnEquals", "StringEquals"] :
      local.publisher_types[key] == "backup" ? [] :
      can(regex("^[[:ascii:]]+$", arn)) ? ["ArnLike", "StringEquals"] : ["StringEquals"]
    )
  }

  publisher_conditions = {
    for key, arn in var.publishers : key => {
      for test, condition in {
        ArnEquals = {
          "aws:SourceArn" = arn
        }
        ArnLike = {
          "aws:SourceArn" = arn
        }
        StringEquals = {
          "aws:SourceAccount" = local.account_id
        }
      } : test => condition if contains(local.publisher_condition_tests[key], test)
    }
  }

  topic_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid       = "DenyInsecureTransport"
          Effect    = "Deny"
          Principal = "*"
          Action    = "SNS:Publish"
          Resource  = aws_sns_topic.this.arn
          Condition = {
            Bool = {
              "aws:SecureTransport" = "false"
            }
          }
        },
      ],
      [
        for key, arn in var.publishers : {
          for field, value in {
            Sid    = "Publisher${title(key)}"
            Effect = "Allow"
            Principal = {
              Service = local.publisher_principals[local.publisher_types[key]]
            }
            Action    = "SNS:Publish"
            Resource  = aws_sns_topic.this.arn
            Condition = length(local.publisher_conditions[key]) == 0 ? null : local.publisher_conditions[key]
          } : field => value if value != null
        }
      ],
      [
        for sid, statement in var.policy_statements : {
          for field, value in {
            Sid    = sid
            Effect = "Allow"
            Principal = {
              for type, principals in {
                Service = statement.service_principals
                AWS     = statement.aws_principals
              } : type => principals if length(principals) > 0
            }
            Action   = statement.actions
            Resource = aws_sns_topic.this.arn
            Condition = length(statement.conditions) == 0 ? null : {
              for test in distinct([for condition in statement.conditions : condition.test]) : test => {
                for variable, values in {
                  for condition in statement.conditions : condition.variable => condition.values... if condition.test == test
                } : variable => distinct(flatten(values))
              }
            }
          } : field => value if value != null
        }
      ],
    )
  })

  data_protection_policy = jsonencode({
    for field, value in {
      Name        = coalesce(var.data_protection.name, local.rendered_name)
      Description = var.data_protection.description
      Version     = "2021-06-01"
      Statement = [
        for statement in var.data_protection.statements : {
          Sid            = statement.sid
          DataDirection  = statement.direction
          Principal      = statement.principals
          DataIdentifier = statement.data_identifiers
          Operation = {
            for operation, body in {
              Deny = {}
              Audit = statement.audit == null ? null : {
                for field, value in {
                  SampleRate = tostring(statement.audit.sample_rate)
                  FindingsDestination = {
                    for target, destination in {
                      CloudWatchLogs = {
                        LogGroup = statement.audit.findings_destination.log_group
                      }
                      Firehose = {
                        DeliveryStream = statement.audit.findings_destination.delivery_stream
                      }
                      S3 = {
                        Bucket = statement.audit.findings_destination.bucket
                      }
                    } : target => destination if one(values(destination)) != null
                  }
                  NoFindingsDestination = {
                    for target, destination in {
                      CloudWatchLogs = {
                        LogGroup = statement.audit.no_findings_destination.log_group
                      }
                      Firehose = {
                        DeliveryStream = statement.audit.no_findings_destination.delivery_stream
                      }
                      S3 = {
                        Bucket = statement.audit.no_findings_destination.bucket
                      }
                    } : target => destination if one(values(destination)) != null
                  }
                } : field => value if length(value) > 0
              }
              Deidentify = statement.deidentify == null ? null : {
                for config, body in {
                  RedactConfig = {}
                  MaskConfig = {
                    MaskWithCharacter = statement.deidentify.mask_character
                  }
                } : config => body if(config == "RedactConfig") == statement.deidentify.redact
              }
            } : operation => body if operation == statement.operation
          }
        }
      ]
    } : field => value if value != null
  })

  # Default alarm definitions (standard 03 section 3.1); callers override thresholds by key.
  alarm_defaults = {
    notifications_failed = {
      metric_name = "NumberOfNotificationsFailed"
      threshold   = 1
      description = "SNS topic ${local.topic_name} stopped retrying delivery to an SQS or Lambda subscriber. Check the queue policy (sns.amazonaws.com sqs:SendMessage with aws:SourceArn = this topic), the queue key grants for sns.amazonaws.com and the Lambda resource permission for this topic, then inspect the subscription dead-letter queue."
    }
    redriven_to_dlq = {
      metric_name = "NumberOfNotificationsRedrivenToDlq"
      threshold   = 1
      description = "Messages from SNS topic ${local.topic_name} are landing in a subscription dead-letter queue. Find the failing subscription, fix its endpoint (queue policy, key grant, Lambda permission or availability), then redrive the DLQ messages."
    }
    redrive_failed = {
      metric_name = "NumberOfNotificationsFailedToRedriveToDlq"
      threshold   = 1
      description = "SNS topic ${local.topic_name} could not move failed messages to a subscription dead-letter queue, so they are lost. Check that the DLQ exists, that its queue policy allows sns.amazonaws.com SQS:SendMessage for this topic and that its key grants sns.amazonaws.com kms:Decrypt and kms:GenerateDataKey*."
    }
  }

  alarm_definitions = {
    for key, alarm in local.alarm_defaults : key => {
      description = alarm.description
      namespace   = "AWS/SNS"
      metric_name = alarm.metric_name
      dimensions = {
        TopicName = local.topic_name
      }
      statistic           = "Sum"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 300
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
