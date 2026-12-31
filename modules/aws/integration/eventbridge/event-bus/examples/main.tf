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
  region = local.region
}

provider "aws" {
  alias  = "partner"
  region = local.region

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-bus-alarms"
  bus_context     = "arn:aws:events:${local.region}:${local.account_id}:event-busv2/shop-prod-orders/*"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"

  key_policy_statements = {
    event-bus = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:Encrypt", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [
        { test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = [local.bus_context] },
      ]
    }

    partner-uses-bus = {
      principals = { AWS = ["arn:aws:iam::${local.partner_account}:root"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "kms:ViaService", values = ["events.${local.region}.amazonaws.com"] },
        { test = "StringLike", variable = "kms:EncryptionContext:aws:events:event-busv2:arn", values = [local.bus_context] },
      ]
    }

    failed-uploads = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
    }

    subscriber-logs = {
      principals = { Service = ["events.amazonaws.com", "delivery.logs.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] }]
    }

    logs = {
      principals = { Service = ["logs.${local.region}.amazonaws.com"] }
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      conditions = [
        { test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
      ]
    }
  }

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "bus-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "billing_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "billing"
  kms_key_arn = module.kms.arn
}

module "undelivered_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "undelivered-events"
  kms_key_arn = module.kms.arn
  producers   = { uploads = "arn:aws:events:${local.region}:${local.account_id}:rule/*" }
}

module "orders_bus" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "orders"
  description       = "Events of orders, for all teams."
  tags              = { Team = "orders" }
  encryption        = "customer_key"
  kms_key_arn       = module.kms.arn
  retention_in_days = 7

  shared_with = {
    partner      = { principal = local.partner_account, access = ["subscribe"] }
    organization = { principal = "o-a1b2c3d4e5", access = ["publish"] }
  }

  policy_statements = {
    PartnerMustNameTenant = {
      effect     = "Deny"
      actions    = ["events:CreateSubscriber", "events:UpdateSubscriber"]
      principals = ["arn:aws:iam::${local.partner_account}:root"]
      conditions = [{ test = "Null", variable = "events:Metadata/tenant", values = ["true"] }]
    }
  }

  event_sources = {
    uploads = {
      service           = "aws.s3"
      description       = "New invoices in the bucket."
      pattern           = jsonencode({ detail-type = ["Object Created"], detail = { bucket = { name = ["shop-prod-invoices"] } } })
      dead_letter_queue = { arn = module.undelivered_queue.ready_arn }
    }
  }

  subscribers = {
    billing = {
      target_arn           = module.billing_queue.arn
      description          = "Orders over 500 for the billing team."
      dead_letter_queue    = { arn = module.undelivered_queue.arn }
      transform            = "{% { \"order\": $events.Data.detail.orderId, \"total\": $events.Data.detail.total } %}"
      message_attributes   = { source = "{% $events.SystemMetadata.\"aws:Source\" %}" }
      batch_size           = 10
      batch_window_seconds = 5
      retry                = { max_attempts = 185, max_age_seconds = 86400 }

      filters = {
        data            = jsonencode({ detail = { total = [{ numeric = [">", 500] }] } })
        system_metadata = jsonencode({ "aws:Source" = ["com.example.orders"] })
      }
    }

    ledger = {
      target_arn               = "arn:aws:sqs:${local.region}:${local.account_id}:shop-prod-ledger.fifo"
      dead_letter_queue        = { arn = "arn:aws:sqs:${local.region}:${local.account_id}:shop-prod-ledger-failed.fifo" }
      fifo                     = true
      message_group_id         = "{% $events.SystemMetadata.EventGroupId %}"
      message_deduplication_id = "{% $events.SystemMetadata.\"aws:EventId\" %}"
      replay                   = {}
    }

    invoices = {
      target_arn        = "arn:aws:lambda:${local.region}:${local.account_id}:function:read-invoice:live"
      dead_letter_queue = { arn = module.undelivered_queue.arn }
      wait_for_result   = true
      timeout_seconds   = 30
      batch_size        = 1
      filters           = { system_metadata = jsonencode({ "aws:Source" = ["aws.s3"] }) }
    }

    analytics = {
      target_arn    = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-prod-analytics"
      partition_key = "{% $events.SystemMetadata.\"aws:EventId\" %}"
      transform     = "WITH_METADATA"
      paused        = true
    }

    carrier = {
      target_arn        = "arn:aws:events:${local.region}:${local.account_id}:api-destination/carrier/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
      dead_letter_queue = { arn = module.undelivered_queue.arn }

      http = {
        path_values = ["shipments"]
        headers     = { X-Source = "shop" }
        query       = { mode = "async" }
      }
    }

    report = {
      target_arn        = "arn:aws:events:::aws-sdk:ecs:runTask"
      dead_letter_queue = { arn = module.undelivered_queue.arn }

      api_call = {
        input = jsonencode({
          Cluster              = "shop-prod"
          TaskDefinition       = "shop-prod-report"
          LaunchType           = "FARGATE"
          NetworkConfiguration = { AwsvpcConfiguration = { Subnets = ["subnet-0a1b2c3d4e5f60718"] } }
        })

        permissions = {
          run = {
            actions   = ["ecs:RunTask"]
            resources = ["arn:aws:ecs:${local.region}:${local.account_id}:task-definition/shop-prod-report:*"]
          }

          pass-role = {
            actions   = ["iam:PassRole"]
            resources = ["arn:aws:iam::${local.account_id}:role/shop-prod-report-task"]
          }
        }
      }
    }
  }

  target_kms_key_arns      = { queues = module.kms.arn }
  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/read-schemas"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  subscriber_logs = {
    create            = true
    level             = "INFO"
    include_payload   = "ON_ERROR_ONLY"
    disabled          = ["analytics", "carrier", "invoices", "ledger", "report"]
    retention_in_days = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["analytics_dropped"]
    thresholds    = { ledger_backlog_age = 600000, billing_dead_letters = 5 }
  }
}

module "publisher_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "checkout"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    publish-orders = { json = module.orders_bus.publisher_policy_json }
  }
}

module "partner_subscribers" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/event-bus?ref=<version>"
  providers = { aws = aws.partner }

  application  = "partner"
  environment  = "prod"
  name         = "shop-orders"
  existing_bus = { arn = module.orders_bus.arn }
  encryption   = "aws_key"
  role         = { arn = "arn:aws:iam::${local.partner_account}:role/deliver-events" }

  subscribers = {
    orders = {
      target_arn        = "arn:aws:sqs:${local.region}:${local.partner_account}:orders"
      dead_letter_queue = { arn = "arn:aws:sqs:${local.region}:${local.partner_account}:orders-failed" }
      filters           = { metadata = jsonencode({ tenant = ["partner"] }) }
    }
  }
}
