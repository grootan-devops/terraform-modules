variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_sns_topic" {
    defaults = {
      id  = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
      arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sns_topic.this.name == "shop-dev-orders" && aws_sns_topic.this.kms_master_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_sns_topic.this.signature_version == 2 && aws_sns_topic.this.tracing_config == "PassThrough" && aws_sns_topic.this.maximum_message_size == 262144
    error_message = "The topic must have the rendered name, your key, the newest signature, no own traces and messages of 256 KiB."
  }

  assert {
    condition     = !aws_sns_topic.this.fifo_topic && !aws_sns_topic.this.content_based_deduplication && aws_sns_topic.this.archive_policy == null && aws_sns_topic.this.display_name == null && aws_sns_topic.this.delivery_policy == null
    error_message = "The topic must be a standard topic without an archive, display name and delivery policy."
  }

  assert {
    condition     = aws_sns_topic.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The topic must have the governance tags."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy) == { Version = "2012-10-17", Statement = [{ Sid = "DenyInsecureTransport", Effect = "Deny", Principal = "*", Action = ["SNS:AddPermission", "SNS:DeleteTopic", "SNS:GetTopicAttributes", "SNS:ListSubscriptionsByTopic", "SNS:Publish", "SNS:RemovePermission", "SNS:SetTopicAttributes", "SNS:Subscribe"], Resource = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders", Condition = { Bool = { "aws:SecureTransport" = "false" } } }] }
    error_message = "The policy must refuse calls without TLS and give nobody else access."
  }

  assert {
    condition     = length(aws_sns_topic_subscription.this) == 0 && length(aws_lambda_permission.this) == 0 && length(module.firehose_role) == 0 && length(module.delivery_log_role) == 0 && length(module.delivery_log_groups) == 0 && length(output.alarm_arns) == 0
    error_message = "No subscription, permission, role, log group or alarm by default."
  }

  assert {
    condition     = alltrue([for arn in [aws_sns_topic.this.lambda_failure_feedback_role_arn, aws_sns_topic.this.lambda_success_feedback_role_arn, aws_sns_topic.this.sqs_failure_feedback_role_arn, aws_sns_topic.this.sqs_success_feedback_role_arn, aws_sns_topic.this.firehose_failure_feedback_role_arn, aws_sns_topic.this.firehose_success_feedback_role_arn, aws_sns_topic.this.http_failure_feedback_role_arn, aws_sns_topic.this.http_success_feedback_role_arn] : arn == null])
    error_message = "Delivery logs must be off."
  }

  assert {
    condition     = output.id == "arn:aws:sns:us-east-1:111122223333:shop-dev-orders" && output.arn == output.id && output.ready_arn == output.id && output.name == "shop-dev-orders" && output.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The outputs must name the topic and the key."
  }

  assert {
    condition     = jsondecode(output.publisher_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "SendMessages", Effect = "Allow", Action = ["sns:Publish"], Resource = ["arn:aws:sns:us-east-1:111122223333:shop-dev-orders"] }, { Sid = "UseKeyToSend", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }] }
    error_message = "A publisher may send to this topic only, and use its key."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                 = null
    encryption           = null
    display_name         = null
    maximum_message_size = null
    tracing              = null
    fifo                 = { enabled = null, content_based_deduplication = null, throughput_scope = null, archive_retention_days = null }
    https_delivery       = null
    publishers           = null
    policy_statements    = null
    firehose_role        = { role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    delivery_logs        = { create = null, types = null, success_sample_rate = null, retention_in_days = null, role = null, managed_policy_arns = null, permissions_boundary_arn = null }
    alarms               = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }

    subscriptions = {
      chat = {
        endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", protocol = null, endpoint = null, dead_letter_queue_arn = null, raw_message_delivery = null, filter_policy = null, filter_policy_scope = null,
        auto_confirm = null, confirm_timeout_in_minutes = null, sns_principal = null, replay = null, https_delivery = null
      }
    }
  }

  assert {
    condition     = aws_sns_topic.this.name == "shop-dev-orders" && aws_sns_topic.this.maximum_message_size == 262144 && aws_sns_topic.this.tracing_config == "PassThrough" && !aws_sns_topic.this.fifo_topic && length(module.delivery_log_groups) == 0 && length(output.alarm_arns) == 0 && length(jsondecode(aws_sns_topic_policy.this.policy).Statement) == 1
    error_message = "null must be the same as not set."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["chat"].protocol == "lambda" && !aws_sns_topic_subscription.this["chat"].raw_message_delivery && aws_sns_topic_subscription.this["chat"].redrive_policy == null && aws_lambda_permission.this["chat"].principal == "sns.amazonaws.com"
    error_message = "null in a subscription must be the same as not set."
  }
}

run "whole_objects_null" {
  command = plan

  variables {
    fifo          = null
    subscriptions = null
    firehose_role = null
    delivery_logs = null
    alarms        = null
  }

  assert {
    condition     = !aws_sns_topic.this.fifo_topic && length(aws_sns_topic_subscription.this) == 0 && length(module.delivery_log_groups) == 0
    error_message = "null must be the same as not set."
  }
}

run "calls_of_other_modules" {
  command = apply

  variables {
    publishers = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*", bucket = "arn:aws:s3:::shop-files" }

    policy_statements = {
      EventBridge = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }

    subscriptions = {
      chat = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-chat" }
    }
  }

  assert {
    condition     = [for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid] == ["DenyInsecureTransport", "PublisherAlarms", "PublisherBucket", "EventBridge"]
    error_message = "Alarms, a bucket and EventBridge must each get a statement."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[1] == { Sid = "PublisherAlarms", Effect = "Allow", Principal = { Service = "cloudwatch.amazonaws.com" }, Action = "SNS:Publish", Resource = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders", Condition = { ArnLike = { "aws:SourceArn" = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }, StringEquals = { "aws:SourceAccount" = "111122223333" } } }
    error_message = "Alarms may send only from the given ARN and account."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[2].Principal.Service == "s3.amazonaws.com" && jsondecode(aws_sns_topic_policy.this.policy).Statement[2].Condition == { ArnLike = { "aws:SourceArn" = "arn:aws:s3:::shop-files" }, StringEquals = { "aws:SourceAccount" = "111122223333" } }
    error_message = "A bucket may send only when this account owns it."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[3] == { Sid = "EventBridge", Effect = "Allow", Principal = { Service = ["events.amazonaws.com"] }, Action = ["SNS:Publish"], Resource = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders", Condition = { StringEquals = { "aws:SourceAccount" = ["111122223333"] } } }
    error_message = "EventBridge may send only for the given account."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["chat"].protocol == "lambda" && aws_lambda_permission.this["chat"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-chat" && aws_lambda_permission.this["chat"].source_arn == "arn:aws:sns:us-east-1:111122223333:shop-dev-orders"
    error_message = "A function needs no protocol, and SNS may call it."
  }
}

run "other_publishers" {
  command = apply

  variables {
    publishers = {
      budget = "arn:aws:budgets::444455556666:*"
      rds    = "arn:aws:rds:us-east-1:111122223333:db:shop-*"
      ses    = "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email"
      trail  = "arn:aws:cloudtrail:us-east-1:111122223333:trail/main"
      umlaut = "arn:aws:cloudwatch:us-east-1:444455556666:alarm:Störung"
      vault  = "arn:aws:backup:us-east-1:111122223333:backup-vault:main"
    }
  }

  assert {
    condition     = { for statement in jsondecode(aws_sns_topic_policy.this.policy).Statement : statement.Sid => statement.Principal.Service if statement.Effect == "Allow" } == { PublisherBudget = "budgets.amazonaws.com", PublisherRds = "events.rds.amazonaws.com", PublisherSes = "ses.amazonaws.com", PublisherTrail = "cloudtrail.amazonaws.com", PublisherUmlaut = "cloudwatch.amazonaws.com", PublisherVault = "backup.amazonaws.com" }
    error_message = "Each ARN must lead to its service."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[1].Condition == { ArnLike = { "aws:SourceArn" = "arn:aws:budgets::444455556666:*" }, StringEquals = { "aws:SourceAccount" = "444455556666" } } && jsondecode(aws_sns_topic_policy.this.policy).Statement[2].Condition.StringEquals["aws:SourceAccount"] == "111122223333" && jsondecode(aws_sns_topic_policy.this.policy).Statement[3].Condition.ArnLike["aws:SourceArn"] == "arn:aws:ses:us-east-1:111122223333:configuration-set/shop-prod-email"
    error_message = "Budgets, RDS and SES are limited to the ARN and its account, also of another account."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[4].Condition == { ArnLike = { "aws:SourceArn" = "arn:aws:cloudtrail:us-east-1:111122223333:trail/main" } } && jsondecode(aws_sns_topic_policy.this.policy).Statement[5].Condition == { StringEquals = { "aws:SourceAccount" = "444455556666" } } && !can(jsondecode(aws_sns_topic_policy.this.policy).Statement[6].Condition)
    error_message = "CloudTrail is limited to the trail, an alarm with other letters to the account, and AWS documents no condition for Backup."
  }
}

run "another_account_and_organization" {
  command = apply

  variables {
    policy_statements = {
      Partner = {
        actions        = ["SNS:Subscribe", "sns:Publish"]
        aws_principals = ["arn:aws:iam::444455556666:root", "arn:aws:iam::444455556666:role/app"]
        conditions = [
          { test = "StringEquals", variable = "sns:Protocol", values = ["sqs"] },
          { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["a", "b"] },
          { test = "StringLike", variable = "sns:Endpoint", values = ["arn:aws:sqs:*:444455556666:*"] },
        ]
      }

      Organization = {
        actions        = ["SNS:Publish"]
        aws_principals = ["*"]
        conditions     = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
      }

      Trusted = {
        actions        = ["SNS:Publish"]
        aws_principals = ["arn:aws:iam::111122223333:user/ops"]
      }
    }
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[2] == { Sid = "Partner", Effect = "Allow", Action = ["SNS:Subscribe", "sns:Publish"], Resource = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders", Principal = { AWS = ["arn:aws:iam::444455556666:root", "arn:aws:iam::444455556666:role/app"] }, Condition = { StringEquals = { "sns:Protocol" = ["sqs"], "aws:PrincipalTag/Team" = ["a", "b"] }, StringLike = { "sns:Endpoint" = ["arn:aws:sqs:*:444455556666:*"] } } }
    error_message = "The other account gets exactly the given actions and conditions."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[1].Principal == { AWS = ["*"] } && jsondecode(aws_sns_topic_policy.this.policy).Statement[1].Condition == { StringEquals = { "aws:PrincipalOrgID" = ["o-a1b2c3d4e5"] } } && !can(jsondecode(aws_sns_topic_policy.this.policy).Statement[3].Condition)
    error_message = "The organization needs its condition, and a user of the account none."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption    = "aws_key"
    kms_key_arn   = null
    delivery_logs = { create = true }
  }

  assert {
    condition     = aws_sns_topic.this.kms_master_key_id == "alias/aws/sns" && length(data.aws_kms_key.this) == 0 && output.kms_key_arn == null && module.delivery_log_groups["success"].kms_key_arn == null
    error_message = "aws_key must use the key of AWS for the topic and the logs."
  }

  assert {
    condition     = [for statement in jsondecode(output.publisher_policy_json).Statement : statement.Sid] == ["SendMessages"]
    error_message = "Without a key of yours there is no key statement."
  }
}

run "settings" {
  command = apply

  variables {
    tags                 = { Team = "orders", Environment = "wrong" }
    display_name         = "Shop orders"
    maximum_message_size = 1048576
    tracing              = "Active"
    https_delivery       = {}
  }

  assert {
    condition     = aws_sns_topic.this.display_name == "Shop orders" && aws_sns_topic.this.maximum_message_size == 1048576 && aws_sns_topic.this.tracing_config == "Active" && aws_sns_topic.this.tags["Team"] == "orders" && aws_sns_topic.this.tags["Environment"] == "dev"
    error_message = "Each setting must reach the topic, and the governance tags must win."
  }

  assert {
    condition     = jsondecode(aws_sns_topic.this.delivery_policy) == { http = { defaultHealthyRetryPolicy = { numRetries = 3, numNoDelayRetries = 0, numMinDelayRetries = 0, numMaxDelayRetries = 0, minDelayTarget = 20, maxDelayTarget = 20, backoffFunction = "linear" }, disableSubscriptionOverrides = false } }
    error_message = "The defaults of https_delivery must be those of AWS."
  }
}

run "https_delivery" {
  command = apply

  variables {
    maximum_message_size = 1024

    https_delivery = {
      retries = 50, no_delay_retries = 3, min_delay_retries = 2, max_delay_retries = 35, min_delay_seconds = 1, max_delay_seconds = 60
      backoff = "exponential", max_per_second = 10, content_type = "application/json", allow_overrides = false
    }
  }

  assert {
    condition     = jsondecode(aws_sns_topic.this.delivery_policy) == { http = { defaultHealthyRetryPolicy = { numRetries = 50, numNoDelayRetries = 3, numMinDelayRetries = 2, numMaxDelayRetries = 35, minDelayTarget = 1, maxDelayTarget = 60, backoffFunction = "exponential" }, disableSubscriptionOverrides = true, defaultThrottlePolicy = { maxReceivesPerSecond = 10 }, defaultRequestPolicy = { headerContentType = "application/json" } } }
    error_message = "Each field must reach the delivery policy."
  }

  assert {
    condition     = aws_sns_topic.this.maximum_message_size == 1024
    error_message = "The smallest message size must be accepted."
  }
}

run "fifo" {
  command = apply

  variables {
    fifo       = { enabled = true, content_based_deduplication = true, throughput_scope = "MessageGroup", archive_retention_days = 365 }
    publishers = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }

    subscriptions = {
      ledger = {
        protocol              = "sqs"
        endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:ledger.fifo"
        dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:lost.fifo"
        replay                = { from = "2026-10-01T10:00:00.000Z", to = "2026-10-01T12:00:00Z" }
      }

      reports = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:reports", replay = { from = "2026-10-01T10:00:00Z" } }
    }

    alarms = { create = true }
  }

  assert {
    condition     = aws_sns_topic.this.name == "shop-dev-orders.fifo" && aws_sns_topic.this.tags["Name"] == "shop-dev-orders.fifo" && aws_sns_topic.this.fifo_topic && aws_sns_topic.this.content_based_deduplication && aws_sns_topic.this.fifo_throughput_scope == "MessageGroup" && jsondecode(aws_sns_topic.this.archive_policy) == { MessageRetentionPeriod = "365" }
    error_message = "A FIFO topic needs .fifo in the name and its own settings."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_subscription.this["ledger"].replay_policy) == { PointType = "Timestamp", StartingPoint = "2026-10-01T10:00:00.000Z", EndingPoint = "2026-10-01T12:00:00Z" } && jsondecode(aws_sns_topic_subscription.this["reports"].replay_policy) == { PointType = "Timestamp", StartingPoint = "2026-10-01T10:00:00Z" } && jsondecode(aws_sns_topic_subscription.this["ledger"].redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:lost.fifo" }
    error_message = "Replay and dead-letter queue must reach the subscription, and a standard queue may subscribe too."
  }

  assert {
    condition     = local.alarms["notifications_failed"].dimensions == { TopicName = "shop-dev-orders.fifo" }
    error_message = "The alarms must use the name with .fifo."
  }
}

run "fifo_defaults" {
  command = plan

  variables {
    fifo = { enabled = true }
  }

  assert {
    condition     = aws_sns_topic.this.fifo_throughput_scope == "Topic" && !aws_sns_topic.this.content_based_deduplication && aws_sns_topic.this.archive_policy == null
    error_message = "By default a FIFO topic can still change its scope, and has no archive."
  }
}

run "all_subscriptions" {
  command   = apply
  state_key = "subscriptions"

  variables {
    subscriptions = {
      queue = {
        protocol      = "sqs", endpoint_arn = "arn:aws:sqs:eu-west-1:111122223333:orders", raw_message_delivery = true, dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:lost"
        filter_policy = "{\"order\":{\"status\":[\"paid\"]}}", filter_policy_scope = "MessageBody"
      }
      function  = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = "{\"priority\":[\"high\"]}" }
      far       = { protocol = "lambda", endpoint_arn = "arn:aws:lambda:ap-east-1:111122223333:function:reports:live", sns_principal = "sns.ap-east-1.amazonaws.com" }
      stream    = { protocol = "firehose", endpoint_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders", raw_message_delivery = true }
      mail      = { protocol = "email", endpoint = "team@example.com" }
      mail-json = { protocol = "email-json", endpoint = "tickets@example.com" }
      phone     = { protocol = "sms", endpoint = "+14155550100" }

      web = {
        protocol = "https", endpoint = "https://hooks.example.com/orders", raw_message_delivery = true, auto_confirm = true, confirm_timeout_in_minutes = 5
        https_delivery = {
          retries = 10, no_delay_retries = 1, min_delay_retries = 2, max_delay_retries = 3, min_delay_seconds = 5, max_delay_seconds = 60
          backoff = "geometric", max_per_second = 4, content_type = "application/xml"
        }
      }

      web-default = { protocol = "https", endpoint = "https://hooks.example.com/other", https_delivery = {} }
    }
  }

  assert {
    condition     = { for label, subscription in aws_sns_topic_subscription.this : label => "${subscription.protocol} ${subscription.endpoint}" } == { queue = "sqs arn:aws:sqs:eu-west-1:111122223333:orders", function = "lambda arn:aws:lambda:us-east-1:111122223333:function:chat", far = "lambda arn:aws:lambda:ap-east-1:111122223333:function:reports:live", stream = "firehose arn:aws:firehose:us-east-1:111122223333:deliverystream/orders", mail = "email team@example.com", mail-json = "email-json tickets@example.com", phone = "sms +14155550100", web = "https https://hooks.example.com/orders", web-default = "https https://hooks.example.com/other" }
    error_message = "Each subscription must have its protocol and address."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["queue"].topic_arn == "arn:aws:sns:us-east-1:111122223333:shop-dev-orders" && aws_sns_topic_subscription.this["queue"].raw_message_delivery && jsondecode(aws_sns_topic_subscription.this["queue"].filter_policy) == { order = { status = ["paid"] } } && aws_sns_topic_subscription.this["queue"].filter_policy_scope == "MessageBody" && jsondecode(aws_sns_topic_subscription.this["queue"].redrive_policy) == { deadLetterTargetArn = "arn:aws:sqs:us-east-1:111122223333:lost" }
    error_message = "Filter, raw delivery and dead-letter queue must reach the queue, also in another Region."
  }

  assert {
    condition     = aws_sns_topic_subscription.this["web"].endpoint_auto_confirms && aws_sns_topic_subscription.this["web"].confirmation_timeout_in_minutes == 5 && jsondecode(aws_sns_topic_subscription.this["web"].delivery_policy) == { healthyRetryPolicy = { numRetries = 10, numNoDelayRetries = 1, numMinDelayRetries = 2, numMaxDelayRetries = 3, minDelayTarget = 5, maxDelayTarget = 60, backoffFunction = "geometric" }, throttlePolicy = { maxReceivesPerSecond = 4 }, requestPolicy = { headerContentType = "application/xml" } }
    error_message = "The settings for HTTPS must reach the subscription."
  }

  assert {
    condition     = jsondecode(aws_sns_topic_subscription.this["web-default"].delivery_policy) == { healthyRetryPolicy = { numRetries = 3, numNoDelayRetries = 0, numMinDelayRetries = 0, numMaxDelayRetries = 0, minDelayTarget = 20, maxDelayTarget = 20, backoffFunction = "linear" } } && aws_sns_topic_subscription.this["web-default"].confirmation_timeout_in_minutes == 1 && !aws_sns_topic_subscription.this["web-default"].endpoint_auto_confirms && aws_sns_topic_subscription.this["mail"].delivery_policy == null
    error_message = "The defaults for HTTPS must be those of AWS."
  }

  assert {
    condition     = toset(keys(aws_lambda_permission.this)) == toset(["function", "far"]) && aws_lambda_permission.this["function"].principal == "sns.amazonaws.com" && aws_lambda_permission.this["function"].qualifier == null && aws_lambda_permission.this["function"].region == "us-east-1" && aws_lambda_permission.this["function"].statement_id == "shop-dev-orders-sns-function" && aws_lambda_permission.this["function"].action == "lambda:InvokeFunction"
    error_message = "Only functions get a permission."
  }

  assert {
    condition     = aws_lambda_permission.this["far"].region == "ap-east-1" && aws_lambda_permission.this["far"].principal == "sns.ap-east-1.amazonaws.com" && aws_lambda_permission.this["far"].qualifier == "live" && aws_lambda_permission.this["far"].function_name == "arn:aws:lambda:ap-east-1:111122223333:function:reports"
    error_message = "A function in another Region gets the permission there, for its alias and the principal of that Region."
  }

  assert {
    condition     = length(module.firehose_role) == 1 && aws_sns_topic_subscription.this["stream"].subscription_role_arn == "arn:aws:iam::111122223333:role/mocked" && aws_sns_topic_subscription.this["queue"].subscription_role_arn == null
    error_message = "Only Firehose needs a role."
  }

  assert {
    condition     = local.firehose_statements == { PutRecords = { actions = ["firehose:DescribeDeliveryStream", "firehose:ListDeliveryStreams", "firehose:ListTagsForDeliveryStream", "firehose:PutRecord", "firehose:PutRecordBatch"], resources = ["arn:aws:firehose:us-east-1:111122223333:deliverystream/orders"] } }
    error_message = "The role may write only to the streams of the subscriptions."
  }
}

run "subscriptions_gone" {
  command   = apply
  state_key = "subscriptions"

  assert {
    condition     = length(aws_sns_topic_subscription.this) == 0 && length(aws_lambda_permission.this) == 0 && length(module.firehose_role) == 0 && aws_sns_topic.this.name == "shop-dev-orders"
    error_message = "Without subscriptions the permissions and the role go, and the topic stays."
  }
}

run "long_names" {
  command = plan

  variables {
    application   = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    name          = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    subscriptions = { chat = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
    delivery_logs = { create = true }
    alarms        = { create = true, thresholds = { messages_published = 1 } }
  }

  assert {
    condition     = length(aws_sns_topic.this.name) == 200 && length(aws_lambda_permission.this["chat"].statement_id) == 100 && startswith(aws_lambda_permission.this["chat"].statement_id, "aaaaaaaaaa")
    error_message = "A name of 200 characters must work everywhere, and the ID of the permission is shortened to 100."
  }
}

run "own_firehose_role" {
  command = plan

  variables {
    subscriptions = { stream = { protocol = "firehose", endpoint_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders" } }
    firehose_role = { role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = length(module.firehose_role) == 0 && aws_sns_topic_subscription.this["stream"].subscription_role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "With an own role none is created."
  }
}

run "delivery_logs" {
  command   = apply
  state_key = "delivery-logs"

  variables {
    delivery_logs = { create = true }
  }

  assert {
    condition     = module.delivery_log_groups["success"].name == "sns/us-east-1/111122223333/shop-dev-orders" && module.delivery_log_groups["failure"].name == "sns/us-east-1/111122223333/shop-dev-orders/Failure" && module.delivery_log_groups["failure"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "The module must create both log groups that SNS writes to, with your key."
  }

  assert {
    condition     = alltrue([for arn in [aws_sns_topic.this.lambda_failure_feedback_role_arn, aws_sns_topic.this.lambda_success_feedback_role_arn, aws_sns_topic.this.sqs_failure_feedback_role_arn, aws_sns_topic.this.sqs_success_feedback_role_arn, aws_sns_topic.this.firehose_failure_feedback_role_arn, aws_sns_topic.this.firehose_success_feedback_role_arn, aws_sns_topic.this.http_failure_feedback_role_arn, aws_sns_topic.this.http_success_feedback_role_arn] : arn == "arn:aws:iam::111122223333:role/mocked"])
    error_message = "All four types must use the created role."
  }

  assert {
    condition     = alltrue([for rate in [aws_sns_topic.this.lambda_success_feedback_sample_rate, aws_sns_topic.this.sqs_success_feedback_sample_rate, aws_sns_topic.this.firehose_success_feedback_sample_rate, aws_sns_topic.this.http_success_feedback_sample_rate] : rate == 0])
    error_message = "By default only failures are logged."
  }

  assert {
    condition     = local.delivery_log_statements.WriteLogs.actions == ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"] && toset(local.delivery_log_statements.WriteLogs.resources) == toset(["arn:aws:logs:us-east-1:111122223333:log-group:sns/us-east-1/111122223333/shop-dev-orders", "arn:aws:logs:us-east-1:111122223333:log-group:sns/us-east-1/111122223333/shop-dev-orders:*", "arn:aws:logs:us-east-1:111122223333:log-group:sns/us-east-1/111122223333/shop-dev-orders/Failure", "arn:aws:logs:us-east-1:111122223333:log-group:sns/us-east-1/111122223333/shop-dev-orders/Failure:*"])
    error_message = "The role may write only to the two log groups of this topic."
  }
}

run "delivery_logs_off_again" {
  command   = apply
  state_key = "delivery-logs"

  assert {
    condition     = length(module.delivery_log_groups) == 0 && length(module.delivery_log_role) == 0 && aws_sns_topic.this.sqs_failure_feedback_role_arn == null && aws_sns_topic.this.name == "shop-dev-orders"
    error_message = "Off must remove the logs and the role, and keep the topic."
  }
}

run "some_delivery_logs_with_own_role" {
  command = plan

  variables {
    delivery_logs = { create = true, types = ["https", "sqs"], success_sample_rate = 100, retention_in_days = 30, role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  assert {
    condition     = aws_sns_topic.this.sqs_failure_feedback_role_arn == "arn:aws:iam::111122223333:role/own" && aws_sns_topic.this.http_success_feedback_role_arn == "arn:aws:iam::111122223333:role/own" && aws_sns_topic.this.sqs_success_feedback_sample_rate == 100 && aws_sns_topic.this.http_success_feedback_sample_rate == 100 && aws_sns_topic.this.lambda_failure_feedback_role_arn == null && aws_sns_topic.this.firehose_success_feedback_role_arn == null && length(module.delivery_log_role) == 0 && length(module.delivery_log_groups) == 2
    error_message = "Only the chosen types are logged, with your role."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:operations" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["notifications_failed", "redriven_to_dlq", "redrive_failed", "invalid_attributes", "invalid_message_body"])
    error_message = "messages_published exists only with a threshold."
  }

  assert {
    condition     = local.alarms["notifications_failed"] == { description = local.alarm_defaults["notifications_failed"].description, namespace = "AWS/SNS", metric_name = "NumberOfNotificationsFailed", dimensions = { TopicName = "shop-dev-orders" }, statistic = "Sum", comparison_operator = "GreaterThanOrEqualToThreshold", threshold = 1, period = 300, evaluation_periods = 1, treat_missing_data = "notBreaching" }
    error_message = "The alarm must look at this topic only."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => alarm.metric_name } == { notifications_failed = "NumberOfNotificationsFailed", redriven_to_dlq = "NumberOfNotificationsRedrivenToDlq", redrive_failed = "NumberOfNotificationsFailedToRedriveToDlq", invalid_attributes = "NumberOfNotificationsFilteredOut-InvalidAttributes", invalid_message_body = "NumberOfNotificationsFilteredOut-InvalidMessageBody" }
    error_message = "Each alarm must use its metric."
  }
}

run "alarms_off_again" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Off must remove the alarms."
  }
}

run "alarms_changed" {
  command = plan

  variables {
    alarms = { create = true, disabled = ["redrive_failed", "messages_published"], thresholds = { notifications_failed = 5, messages_published = 100, redrive_failed = 3 } }
  }

  assert {
    condition     = toset(keys(local.alarms)) == toset(["notifications_failed", "redriven_to_dlq", "invalid_attributes", "invalid_message_body"]) && local.alarms["notifications_failed"].threshold == 5
    error_message = "disabled must win over thresholds."
  }
}

run "alarm_for_many_messages" {
  command = plan

  variables {
    alarms = { create = true, thresholds = { messages_published = 100 } }
  }

  assert {
    condition     = local.alarms["messages_published"].threshold == 100 && local.alarms["messages_published"].metric_name == "NumberOfMessagesPublished"
    error_message = "A threshold must create the alarm for many messages."
  }
}

run "china" {
  command   = apply
  state_key = "china"

  variables {
    kms_key_arn   = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    subscriptions = { chat = { endpoint_arn = "arn:aws-cn:lambda:cn-north-1:111122223333:function:chat" } }
    delivery_logs = { create = true }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  assert {
    condition     = local.topic_arn == "arn:aws-cn:sns:cn-north-1:111122223333:shop-dev-orders" && aws_lambda_permission.this["chat"].region == "cn-north-1" && module.delivery_log_groups["success"].name == "sns/cn-north-1/111122223333/shop-dev-orders"
    error_message = "The ARNs must use the partition of the account."
  }
}

run "largest_values" {
  command = plan

  variables {
    display_name  = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    fifo          = { enabled = true, archive_retention_days = 1 }
    delivery_logs = { create = true, success_sample_rate = 0, retention_in_days = 0 }
  }

  assert {
    condition     = length(aws_sns_topic.this.display_name) == 100 && jsondecode(aws_sns_topic.this.archive_policy).MessageRetentionPeriod == "1"
    error_message = "The limits themselves must be accepted."
  }
}

run "refuses_application_with_dot" {
  command = plan

  variables {
    application = "shop.eu"
  }

  expect_failures = [var.application]
}

run "refuses_environment_unknown" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "refuses_name_with_space" {
  command = plan

  variables {
    name = "my orders"
  }

  expect_failures = [var.name]
}

run "refuses_name_too_long" {
  command = plan

  variables {
    name = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  }

  expect_failures = [var.name]
}

run "refuses_too_many_tags" {
  command = plan

  variables {
    tags = { for number in range(47) : "tag-${number}" => "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_tag_key_wrong" {
  command = plan

  variables {
    tags = { "a;b" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_tag_key_of_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "refuses_encryption_off" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "refuses_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/shop"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "refuses_display_name_empty" {
  command = plan

  variables {
    display_name = ""
  }

  expect_failures = [var.display_name]
}

run "refuses_display_name_too_long" {
  command = plan

  variables {
    display_name = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  }

  expect_failures = [var.display_name]
}

run "refuses_message_too_small" {
  command = plan

  variables {
    maximum_message_size = 1023
  }

  expect_failures = [var.maximum_message_size]
}

run "refuses_message_too_large" {
  command = plan

  variables {
    maximum_message_size = 1048577
  }

  expect_failures = [var.maximum_message_size]
}

run "refuses_message_size_with_fraction" {
  command = plan

  variables {
    maximum_message_size = 2000.5
  }

  expect_failures = [var.maximum_message_size]
}

run "refuses_tracing_unknown" {
  command = plan

  variables {
    tracing = "On"
  }

  expect_failures = [var.tracing]
}

run "refuses_scope_unknown" {
  command = plan

  variables {
    fifo = { enabled = true, throughput_scope = "Queue" }
  }

  expect_failures = [var.fifo]
}

run "refuses_archive_too_short" {
  command = plan

  variables {
    fifo = { enabled = true, archive_retention_days = 0 }
  }

  expect_failures = [var.fifo]
}

run "refuses_archive_too_long" {
  command = plan

  variables {
    fifo = { enabled = true, archive_retention_days = 366 }
  }

  expect_failures = [var.fifo]
}

run "refuses_deduplication_without_fifo" {
  command = plan

  variables {
    fifo = { content_based_deduplication = true }
  }

  expect_failures = [var.fifo]
}

run "refuses_scope_without_fifo" {
  command = plan

  variables {
    fifo = { throughput_scope = "MessageGroup" }
  }

  expect_failures = [var.fifo]
}

run "refuses_archive_without_fifo" {
  command = plan

  variables {
    fifo = { archive_retention_days = 1 }
  }

  expect_failures = [var.fifo]
}

run "refuses_too_many_retries" {
  command = plan

  variables {
    https_delivery = { retries = 101 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_negative_retries" {
  command = plan

  variables {
    https_delivery = { no_delay_retries = -1 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_more_phases_than_retries" {
  command = plan

  variables {
    https_delivery = { retries = 3, no_delay_retries = 2, max_delay_retries = 2 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_delay_zero" {
  command = plan

  variables {
    https_delivery = { min_delay_seconds = 0 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_delay_wrong_order" {
  command = plan

  variables {
    https_delivery = { min_delay_seconds = 30 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_delays_over_an_hour" {
  command = plan

  variables {
    https_delivery = { retries = 100, max_delay_retries = 100, max_delay_seconds = 60 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_backoff_unknown" {
  command = plan

  variables {
    https_delivery = { backoff = "random" }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_speed_zero" {
  command = plan

  variables {
    https_delivery = { max_per_second = 0 }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_content_type_unknown" {
  command = plan

  variables {
    https_delivery = { content_type = "text/xml" }
  }

  expect_failures = [var.https_delivery]
}

run "refuses_publisher_label" {
  command = plan

  variables {
    publishers = { my-alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
  }

  expect_failures = [var.publishers]
}

run "refuses_publisher_of_other_service" {
  command = plan

  variables {
    publishers = { rule = "arn:aws:events:us-east-1:111122223333:rule/x" }
  }

  expect_failures = [var.publishers]
}

run "refuses_publisher_of_whole_account" {
  command = plan

  variables {
    publishers = { all = "*" }
  }

  expect_failures = [var.publishers]
}

run "refuses_fifo_with_bucket" {
  command = plan

  variables {
    fifo       = { enabled = true }
    publishers = { bucket = "arn:aws:s3:::shop-files" }
  }

  expect_failures = [var.publishers]
}

run "refuses_fifo_with_vault" {
  command = plan

  variables {
    fifo       = { enabled = true }
    publishers = { vault = "arn:aws:backup:us-east-1:111122223333:backup-vault:main" }
  }

  expect_failures = [var.publishers]
}

run "refuses_fifo_with_ses" {
  command = plan

  variables {
    fifo       = { enabled = true }
    publishers = { ses = "arn:aws:ses:us-east-1:111122223333:identity/example.com" }
  }

  expect_failures = [var.publishers]
}

run "refuses_publisher_with_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    publishers  = { alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*" }
  }

  expect_failures = [var.publishers]
}

run "refuses_sid_with_hyphen" {
  command = plan

  variables {
    policy_statements = { my-app = { actions = ["SNS:Publish"], aws_principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_sid_reserved" {
  command = plan

  variables {
    policy_statements = { DenyInsecureTransport = { actions = ["SNS:Publish"], aws_principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_sid_reserved_for_publishers" {
  command = plan

  variables {
    policy_statements = { PublisherApp = { actions = ["SNS:Publish"], aws_principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_statement_null" {
  command = plan

  variables {
    policy_statements = { Test = null }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_action_star" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:*"], aws_principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_no_action" {
  command = plan

  variables {
    policy_statements = { Test = { actions = [], aws_principals = ["arn:aws:iam::444455556666:root"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_no_principal" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_principal_account_number" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["444455556666"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_unknown" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["example.com"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_condition_twice" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["arn:aws:iam::444455556666:root"], conditions = [{ test = "StringEquals", variable = "sns:Protocol", values = ["sqs"] }, { test = "StringEquals", variable = "SNS:Protocol", values = ["https"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_condition_without_value" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["arn:aws:iam::444455556666:root"], conditions = [{ test = "StringEquals", variable = "sns:Protocol", values = [] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_public_topic" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_public_topic_with_weak_condition" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "StringNotEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_without_source" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["events.amazonaws.com"] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_with_aws_key" {
  command = plan

  variables {
    encryption        = "aws_key"
    kms_key_arn       = null
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["events.amazonaws.com"], conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_subscription_label" {
  command = plan

  variables {
    subscriptions = { "My Chat" = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_null" {
  command = plan

  variables {
    subscriptions = { x = null }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_protocol_http" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "http", endpoint = "http://hooks.example.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_protocol_application" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "application", endpoint_arn = "arn:aws:sns:us-east-1:111122223333:endpoint/GCM/app/x" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_queue_without_protocol" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_no_endpoint" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sqs" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_both_endpoints" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", endpoint = "team@example.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_arn_in_endpoint" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sqs", endpoint = "arn:aws:sqs:us-east-1:111122223333:orders" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_https_address_without_tls" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "http://hooks.example.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_https_address_with_password" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://user:pass@hooks.example.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_email_wrong" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "email", endpoint = "team" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_phone_without_plus" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sms", endpoint = "4155550100" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_dead_letter_queue_wrong" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", dead_letter_queue_arn = "arn:aws:sns:us-east-1:111122223333:x" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_dead_letter_queue_fifo" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:lost.fifo" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_dead_letter_queue_not_fifo" {
  command = plan

  variables {
    fifo          = { enabled = true }
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo", dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:lost" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_fifo_topic_with_function" {
  command = plan

  variables {
    fifo          = { enabled = true }
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_standard_topic_with_fifo_queue" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_large_messages_by_email" {
  command = plan

  variables {
    maximum_message_size = 262145
    subscriptions        = { x = { protocol = "email", endpoint = "team@example.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_large_messages_for_many" {
  command = plan

  variables {
    maximum_message_size = 262145
    subscriptions        = { for number in range(101) : "f${number}" => { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_raw_for_function" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", raw_message_delivery = true } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_not_json" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = "event" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_empty" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = "{}" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_scope_alone" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy_scope = "MessageBody" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_scope_unknown" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = jsonencode({ a = ["b"] }), filter_policy_scope = "Body" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_nested_for_attributes" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = jsonencode({ a = { b = ["c"] } }) } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_filter_with_six_keys" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", filter_policy = jsonencode({ for key in ["a", "b", "c", "d", "e", "f"] : key => ["x"] }) } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_auto_confirm_for_email" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "email", endpoint = "team@example.com", auto_confirm = true } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_timeout_for_function" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", confirm_timeout_in_minutes = 2 } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_https_delivery_for_function" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", https_delivery = {} } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_timeout_zero" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", confirm_timeout_in_minutes = 0 } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_principal_unknown" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", sns_principal = "events.amazonaws.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_principal_for_queue" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders", sns_principal = "sns.ap-east-1.amazonaws.com" } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_replay_without_archive" {
  command = plan

  variables {
    fifo          = { enabled = true }
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders", replay = { from = "2026-10-01T10:00:00Z" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_replay_time_wrong" {
  command = plan

  variables {
    fifo          = { enabled = true, archive_retention_days = 7 }
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders", replay = { from = "2026-10-01" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_replay_wrong_order" {
  command = plan

  variables {
    fifo          = { enabled = true, archive_retention_days = 7 }
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws:sqs:us-east-1:111122223333:orders", replay = { from = "2026-10-01T10:00:00Z", to = "2026-10-01T09:00:00Z" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_too_many_retries" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", https_delivery = { retries = 101 } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_delay_wrong_order" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", https_delivery = { min_delay_seconds = 30 } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_backoff_unknown" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", https_delivery = { backoff = "random" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_content_type_needs_raw" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", https_delivery = { content_type = "text/xml" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_subscription_content_type_unknown" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "https", endpoint = "https://hooks.example.com/orders", raw_message_delivery = true, https_delivery = { content_type = "image/png" } } }
  }

  expect_failures = [var.subscriptions]
}

run "refuses_function_of_other_account" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:444455556666:function:chat" } }
  }

  expect_failures = [aws_sns_topic_subscription.this]
}

run "refuses_queue_of_other_partition" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "sqs", endpoint_arn = "arn:aws-cn:sqs:cn-north-1:111122223333:orders" } }
  }

  expect_failures = [aws_sns_topic_subscription.this]
}

run "refuses_stream_of_other_region" {
  command = plan

  variables {
    subscriptions = { x = { protocol = "firehose", endpoint_arn = "arn:aws:firehose:eu-west-1:111122223333:deliverystream/orders" } }
  }

  expect_failures = [aws_sns_topic_subscription.this]
}

run "refuses_dead_letter_queue_of_other_region" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", dead_letter_queue_arn = "arn:aws:sqs:eu-west-1:111122223333:lost" } }
  }

  expect_failures = [aws_sns_topic_subscription.this]
}

run "refuses_dead_letter_queue_of_other_account" {
  command = plan

  variables {
    subscriptions = { x = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:chat", dead_letter_queue_arn = "arn:aws:sqs:us-east-1:444455556666:lost" } }
  }

  expect_failures = [aws_sns_topic_subscription.this]
}

run "refuses_log_type_unknown" {
  command = plan

  variables {
    delivery_logs = { create = true, types = ["sms"] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_no_log_type" {
  command = plan

  variables {
    delivery_logs = { create = true, types = [] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_sample_rate_over_100" {
  command = plan

  variables {
    delivery_logs = { create = true, success_sample_rate = 101 }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_retention_unknown" {
  command = plan

  variables {
    delivery_logs = { create = true, retention_in_days = 4 }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_alarm_topic_wrong" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "operations" }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_unknown" {
  command = plan

  variables {
    alarms = { disabled = ["cpu"] }
  }

  expect_failures = [var.alarms]
}

run "refuses_threshold_unknown" {
  command = plan

  variables {
    alarms = { thresholds = { cpu = 1 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_threshold_zero" {
  command = plan

  variables {
    alarms = { thresholds = { notifications_failed = 0 } }
  }

  expect_failures = [var.alarms]
}

run "refuses_alarm_to_itself" {
  command = plan

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-dev-orders" }
  }

  expect_failures = [aws_sns_topic_policy.this]
}

run "refuses_firehose_role_wrong_arn" {
  command = plan

  variables {
    firehose_role = { role = { arn = "own" } }
  }

  expect_failures = [var.firehose_role]
}

run "refuses_firehose_role_own_with_policies" {
  command = plan

  variables {
    firehose_role = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  expect_failures = [var.firehose_role]
}

run "refuses_firehose_role_own_with_boundary" {
  command = plan

  variables {
    firehose_role = { role = { arn = "arn:aws:iam::111122223333:role/own" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  expect_failures = [var.firehose_role]
}

run "refuses_firehose_role_wrong_policy" {
  command = plan

  variables {
    firehose_role = { managed_policy_arns = ["ReadOnlyAccess"] }
  }

  expect_failures = [var.firehose_role]
}

run "refuses_firehose_role_wrong_boundary" {
  command = plan

  variables {
    firehose_role = { permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.firehose_role]
}

run "refuses_delivery_logs_wrong_arn" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "own" } }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_delivery_logs_own_with_policies" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_delivery_logs_own_with_boundary" {
  command = plan

  variables {
    delivery_logs = { role = { arn = "arn:aws:iam::111122223333:role/own" }, permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_delivery_logs_wrong_policy" {
  command = plan

  variables {
    delivery_logs = { managed_policy_arns = ["ReadOnlyAccess"] }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_delivery_logs_wrong_boundary" {
  command = plan

  variables {
    delivery_logs = { permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.delivery_logs]
}

run "refuses_disabled_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = false, key_state = "Disabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_asymmetric_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_signing_key" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_other_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this
    values = { enabled = true, key_state = "Enabled", key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_key_of_other_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}

run "refuses_any_organization" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgID", values = ["o-*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_any_account" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalAccount", values = ["????????????"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_any_organization_path" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-*/r-ab12/*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_organization_path_without_any_value" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_of_any_account" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["events.amazonaws.com"], conditions = [{ test = "StringLike", variable = "aws:SourceAccount", values = ["*"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_of_other_accounts" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["events.amazonaws.com"], conditions = [{ test = "StringNotEquals", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "refuses_service_with_optional_source" {
  command = plan

  variables {
    policy_statements = { Test = { actions = ["SNS:Publish"], service_principals = ["events.amazonaws.com"], conditions = [{ test = "StringEqualsIfExists", variable = "aws:SourceAccount", values = ["111122223333"] }] } }
  }

  expect_failures = [var.policy_statements]
}

run "organization_path_and_account" {
  command = apply

  variables {
    policy_statements = {
      Account = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "StringEquals", variable = "aws:PrincipalAccount", values = ["444455556666"] }] }
      Path    = { actions = ["SNS:Publish"], aws_principals = ["*"], conditions = [{ test = "ForAnyValue:StringLike", variable = "aws:PrincipalOrgPaths", values = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*"] }] }
    }
  }

  assert {
    condition     = jsondecode(aws_sns_topic_policy.this.policy).Statement[2].Condition == { "ForAnyValue:StringLike" = { "aws:PrincipalOrgPaths" = ["o-a1b2c3d4e5/r-ab12/ou-ab12-11111111/*"] } } && jsondecode(aws_sns_topic_policy.this.policy).Statement[1].Condition == { StringEquals = { "aws:PrincipalAccount" = ["444455556666"] } }
    error_message = "A part of the organization and one account must be accepted."
  }
}

run "wrong_service_source_account_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringLike", variable = "aws:SourceAccount", values = ["????????????"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_star" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_account" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:*:rule/x"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_arn_any_bucket" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "wrong_service_source_organization_wildcards" {
  command = plan

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringLike", variable = "aws:SourceOrgID", values = ["o-*"] }]
      }
    }
  }

  expect_failures = [var.policy_statements]
}

run "service_source_account" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sns_topic_policy.this.policy, "111122223333")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_arn" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:events:us-east-1:111122223333:rule/*"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sns_topic_policy.this.policy, "arn:aws:events:us-east-1:111122223333:rule/*")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_bucket" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:aws:s3:::shop-prod-uploads"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sns_topic_policy.this.policy, "arn:aws:s3:::shop-prod-uploads")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "service_source_organization" {
  command = apply

  variables {
    policy_statements = {
      Service = {
        actions            = ["SNS:Publish"]
        service_principals = ["events.amazonaws.com"]
        conditions         = [{ test = "StringEquals", variable = "aws:SourceOrgID", values = ["o-a1b2c3d4e5"] }]
      }
    }
  }

  assert {
    condition     = strcontains(aws_sns_topic_policy.this.policy, "o-a1b2c3d4e5")
    error_message = "A service that is limited to one source must be accepted."
  }
}

run "region_first" {
  command   = apply
  state_key = "region"
}

run "region_moved" {
  command   = plan
  state_key = "region"

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-3:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  override_data {
    target = data.aws_region.current
    values = { region = "eu-west-3" }
  }

  expect_failures = [terraform_data.location]
}

run "region_back" {
  command   = plan
  state_key = "region"
}
