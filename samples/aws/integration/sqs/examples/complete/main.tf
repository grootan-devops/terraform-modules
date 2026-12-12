# Complete prod example: FIFO queue with an SNS producer, an EventBridge producer,
# a Lambda consumer role, alarm notifications, a tuned alarm threshold and caller
# tags. The SNS topics, EventBridge rule and IAM role stand in for resources that
# other modules own in a real stack; this module takes them as contracts.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.0.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"

  # Organization tags belong here, not in the module (standard 3.6).
  default_tags {
    tags = {
      CostCenter = "payments"
    }
  }
}

###############################################################################
# Stand-ins for resources owned elsewhere
###############################################################################

resource "aws_sns_topic" "alerts" {
  name = "core-prod-alerts"
}

resource "aws_sns_topic" "order_events" {
  name                        = "core-prod-order-events.fifo"
  fifo_topic                  = true
  content_based_deduplication = true
}

resource "aws_cloudwatch_event_rule" "nightly_reconcile" {
  name                = "core-prod-nightly-reconcile"
  schedule_expression = "cron(0 2 * * ? *)"
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "worker" {
  name               = "core-prod-orders-worker"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

###############################################################################
# The module
###############################################################################

module "orders_queue" {
  # Placeholder ref: replace with the released tag your stack pins.
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=aws/sqs/v1.0.0"

  application = "core"
  environment = "prod"
  name        = "orders"

  queue = {
    fifo_queue                  = true
    content_based_deduplication = true
    deduplication_scope         = "messageGroup"
    fifo_throughput_limit       = "perMessageGroupId"
    # Lambda guidance: at least 6x the function timeout (here a 30 s function).
    visibility_timeout_seconds = 180
    message_retention_seconds  = 345600
  }

  dlq = {
    max_receive_count = 5
  }

  producers = {
    order_events      = { type = "sns", arn = aws_sns_topic.order_events.arn }
    nightly_reconcile = { type = "eventbridge", arn = aws_cloudwatch_event_rule.nightly_reconcile.arn }
  }

  event_sources = {
    worker = { role_arn = aws_iam_role.worker.arn }
  }

  alarms = {
    sns_topic_arn = aws_sns_topic.alerts.arn
    thresholds = {
      # Worst-case processing is ~5 minutes, so alarm at 50% above it.
      queue_oldest_message_age = 450
    }
  }

  kms = {
    mode = "create"
  }

  tags = {
    Team = "orders"
  }
}

###############################################################################
# Wiring that stays with the caller
###############################################################################

resource "aws_sns_topic_subscription" "orders" {
  topic_arn            = aws_sns_topic.order_events.arn
  protocol             = "sqs"
  endpoint             = module.orders_queue.arn
  raw_message_delivery = true
}

resource "aws_cloudwatch_event_target" "orders" {
  rule = aws_cloudwatch_event_rule.nightly_reconcile.name
  arn  = module.orders_queue.arn

  sqs_target {
    message_group_id = "reconcile"
  }
}

output "queue_arn" {
  description = "Source queue ARN."
  value       = module.orders_queue.arn
}

output "queue_url" {
  description = "Source queue URL."
  value       = module.orders_queue.queue_url
}

output "dlq_url" {
  description = "DLQ URL for inspection and redrive."
  value       = module.orders_queue.dlq_url
}

output "kms_key_arn" {
  description = "Key that encrypts both queues."
  value       = module.orders_queue.kms_key_arn
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.orders_queue.alarm_arns
}
