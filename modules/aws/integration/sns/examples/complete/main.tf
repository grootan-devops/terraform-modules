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

# A standard topic with SQS and Lambda subscribers, service publishers, an extra Allow statement
# and alarms. Every ARN is a placeholder in the example account 111122223333. In a real stack
# pass the outputs of security/kms, integration/sqs, compute/lambda and the alarm topic's module.
module "topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "events"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  tags = {
    Team = "payments"
  }

  topic = {
    maximum_message_size = 262144
    signature_version    = 2
    tracing_config       = "Active"
  }

  # Each queue's policy must allow sns.amazonaws.com sqs:SendMessage from this topic, and each
  # DLQ must allow the same (see the README). The Lambda function needs a lambda:InvokeFunction
  # permission for sns.amazonaws.com with this topic as the source ARN.
  subscriptions = {
    fulfilment = {
      endpoint_arn          = "arn:aws:sqs:us-east-1:111122223333:orders-prod-fulfilment"
      dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders-prod-fulfilment-dlq"
      raw_message_delivery  = true
      filter_policy = jsonencode({
        eventType = ["order_placed", "order_cancelled"]
      })
      filter_policy_scope = "MessageBody"
    }
    audit = {
      endpoint_arn          = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-audit"
      dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:orders-prod-audit-dlq"
    }
  }

  publishers = {
    uploads = "arn:aws:s3:::orders-prod-uploads"
    alarms  = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
    backups = "arn:aws:backup:us-east-1:111122223333:backup-vault:orders-prod-vault"
  }

  policy_statements = {
    AllowReportingRole = {
      actions        = ["SNS:GetTopicAttributes", "SNS:ListSubscriptionsByTopic"]
      aws_principals = ["arn:aws:iam::111122223333:role/orders-prod-reporting"]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:platform-prod-alerts"
    thresholds = {
      notifications_failed = 5
    }
  }
}

output "topic_arn" {
  value = module.topic.arn
}

output "subscription_arns" {
  value = module.topic.subscription_arns
}

output "alarm_arns" {
  value = module.topic.alarm_arns
}
