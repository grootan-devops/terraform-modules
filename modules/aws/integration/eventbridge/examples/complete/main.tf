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

# Rules, targets, an archive and a schedule on one custom bus. Placeholder ARNs shown.
module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"

  bus_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "OrdersAccountPut"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::444455556666:root" }
      Action    = "events:PutEvents"
      Resource  = "arn:aws:events:us-east-1:111122223333:event-bus/shop-prod-orders"
    }]
  })

  rules = {
    order_created = {
      description   = "Route created orders"
      event_pattern = jsonencode({ "detail-type" = ["OrderCreated"] })
    }
  }

  targets = {
    fulfilment = {
      rule_name       = "order_created"
      arn             = "arn:aws:sqs:us-east-1:111122223333:shop-prod-fulfilment"
      dead_letter_arn = "arn:aws:sqs:us-east-1:111122223333:shop-prod-fulfilment-dlq"
      retry_policy = {
        maximum_event_age_in_seconds = 3600
        maximum_retry_attempts       = 5
      }
    }
  }

  archives = {
    orders = {
      description    = "Replay window for order events"
      event_pattern  = jsonencode({ source = ["shop.orders"] })
      retention_days = 30
    }
  }

  schedules = {
    nightly_report = {
      schedule_expression = "cron(0 2 * * ? *)"
      target_arn          = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-report"
      role_arn            = "arn:aws:iam::111122223333:role/shop-prod-scheduler"
    }
  }

  cloudwatch_logs = {
    retention_in_days = 90
    kms_key_arn       = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  }
}

output "bus_arn" {
  value = module.events.bus_arn
}
