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

# In a real stack these come from security/kms (arn), integration/dlq (arn),
# integration/sns (arn) and the consumer's role module (arn). Placeholders are shown.
locals {
  kms_key_arn           = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  dead_letter_queue_arn = "arn:aws:sqs:us-east-1:111122223333:shop-prod-orders-dlq"
  alerts_topic_arn      = "arn:aws:sns:us-east-1:111122223333:shop-prod-alerts"
}

module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "orders"
  kms_key_arn           = local.kms_key_arn
  dead_letter_queue_arn = local.dead_letter_queue_arn
  max_receive_count     = 5

  queue = {
    visibility_timeout_seconds        = 180
    message_retention_seconds         = 1209600
    delay_seconds                     = 0
    max_message_size                  = 1048576
    receive_wait_time_seconds         = 20
    kms_data_key_reuse_period_seconds = 300
  }

  producers = {
    orderEvents = "arn:aws:sns:us-east-1:111122223333:shop-prod-order-events"
    uploads     = "arn:aws:s3:::shop-prod-uploads"
    nightly     = "arn:aws:events:us-east-1:111122223333:rule/shop-prod-nightly"
    api         = "arn:aws:iam::111122223333:role/shop-prod-api"
  }

  event_sources = {
    worker = "arn:aws:iam::111122223333:role/shop-prod-orders-worker"
  }

  queue_policy_statements = {
    AllowAuditRead = {
      actions = ["sqs:GetQueueAttributes"]
      principals = [
        {
          type        = "AWS"
          identifiers = ["arn:aws:iam::111122223333:role/shop-prod-audit"]
        },
      ]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = local.alerts_topic_arn
    thresholds = {
      queue_oldest_message_age = 3600
    }
  }

  tags = {
    Team = "orders"
  }
}

output "queue_arn" {
  value = module.orders_queue.arn
}

output "queue_url" {
  value = module.orders_queue.url
}

# Attach this to the worker role (for example as an inline policy of its role module).
output "consumer_policy_json" {
  value = module.orders_queue.consumer_policy_json
}

output "alarm_arns" {
  value = module.orders_queue.alarm_arns
}
