terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# Dead-letter queue shared by two source queues, with direct senders (an SNS
# subscription DLQ, an EventBridge rule target DLQ and a Lambda execution role
# for async failures), an event-bus DLQ statement and both alarms. The caller's
# key policy must carry the statements listed in the module README.
module "dlq" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/dlq?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0f9e8d7c-6b5a-4c3d-9e8f-7a6b5c4d3e2f"

  source_queue_arns = [
    "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders",
    "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders-priority",
  ]

  queue = {
    fifo                              = false
    message_retention_seconds         = 1209600
    visibility_timeout_seconds        = 60
    max_message_size                  = 1048576
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  producers = {
    OrdersTopic  = "arn:aws:sns:us-east-1:111122223333:shop-prod-orders"
    OrdersRule   = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-orders"
    OrdersWorker = "arn:aws:iam::111122223333:role/shop-prod-orders-worker"
  }

  queue_policy_statements = {
    OrdersBusDlq = {
      actions = ["sqs:SendMessage"]
      principals = [
        {
          type        = "Service"
          identifiers = ["events.amazonaws.com"]
        }
      ]
      conditions = [
        {
          test     = "ArnEquals"
          variable = "aws:SourceArn"
          values   = ["arn:aws:events:us-east-1:111122223333:event-bus/shop-prod-orders"]
        }
      ]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
    thresholds = {
      dlq_oldest_message_age = 259200
    }
  }

  tags = {
    Team = "orders"
  }
}

output "dlq_arn" {
  description = "Pass this to integration/sqs dead_letter_queue_arn of each source queue."
  value       = module.dlq.arn
}

output "dlq_url" {
  description = "DLQ URL for StartMessageMoveTask and readers."
  value       = module.dlq.url
}

output "dlq_alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.dlq.alarm_arns
}
