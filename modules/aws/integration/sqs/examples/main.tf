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

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  region          = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "messages"

  service_principals = {
    for service in ["cloudwatch", "s3", "sns"] : service => {
      service         = "${service}.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    # AWS documents no source account for EventBridge and a queue. The policy of the queue decides which rule may send.
    events = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "Bool", variable = "aws:PrincipalIsAWSService", values = ["true"] }]
    }

    partner-sends = {
      principals = { AWS = ["arn:aws:iam::${local.partner_account}:role/checkout"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "order_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
}

module "invoices" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "invoices"
  kms_key_arn = module.kms.arn

  notifications = {
    queues = { new-invoice = { arn = module.orders.ready_arn, prefix = "new/" } }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }

  encryption                        = "customer_key"
  kms_key_arn                       = module.kms.arn
  kms_data_key_reuse_period_seconds = 3600

  visibility_timeout_seconds = 180
  message_retention_seconds  = 604800
  delay_seconds              = 5
  max_message_size           = 262144
  receive_wait_time_seconds  = 20

  dead_letter_queue = {
    create                    = true
    max_receive_count         = 5
    message_retention_seconds = 1209600
  }

  producers = {
    order-topic = module.order_topic.arn
    invoices    = module.invoices.arn
    new-orders  = module.order_rules.arns["new-order"]
    partner     = "arn:aws:iam::${local.partner_account}:role/checkout"
  }

  consumers = {
    worker = module.worker_role.arn
  }

  policy_statements = {
    OrganizationReadsSettings = {
      actions        = ["sqs:GetQueueAttributes", "sqs:GetQueueUrl"]
      aws_principals = ["*"]
      conditions     = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] }]
    }
    NobodyDeletesAllMessages = {
      effect         = "Deny"
      actions        = ["sqs:PurgeQueue"]
      aws_principals = ["*"]
      conditions     = [{ test = "ArnNotLike", variable = "aws:PrincipalArn", values = ["arn:aws:iam::${local.account_id}:role/on-call"] }]
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = []
    thresholds    = { dead_letter_messages = 1, oldest_message_age = 3600, backlog = 1000 }
  }
}

resource "aws_sns_topic_subscription" "orders" {
  topic_arn = module.order_topic.arn
  protocol  = "sqs"
  endpoint  = module.orders.ready_arn

  redrive_policy = jsonencode({ deadLetterTargetArn = module.undelivered.ready_arn })
}

module "order_rules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  rules = {
    new-order = {
      pattern = jsonencode({ source = ["shop.checkout"], "detail-type" = ["Order Created"] })

      targets = {
        orders = {
          type              = "sqs"
          arn               = module.orders.arn
          dead_letter_queue = { arn = module.undelivered.arn }
        }
      }
    }
  }
}

module "worker_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "order-worker"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    receive-orders = { json = module.orders.consumer_policy_json }
    send-payments  = { json = module.payments.producer_policy_json }
  }
}

module "undelivered" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "undelivered"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }

  producers = {
    new-orders  = module.order_rules.arns["new-order"]
    order-topic = module.order_topic.arn
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["oldest_message_age"]
    thresholds    = { backlog = 1 }
  }
}

module "payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application                 = "shop"
  environment                 = "prod"
  name                        = "payments"
  kms_key_arn                 = module.kms.arn
  fifo                        = true
  content_based_deduplication = true
  deduplication_scope         = "messageGroup"
  fifo_throughput_limit       = "perMessageGroupId"
  dead_letter_queue           = { max_receive_count = 3 }
}

module "emails" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "emails"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { existing = { arn = module.mail_failed.ready_arn } }
}

module "receipts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "receipts"
  kms_key_arn       = module.kms.arn
  dead_letter_queue = { existing = { arn = module.mail_failed.ready_arn } }
}

module "mail_failed" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application               = "shop"
  environment               = "prod"
  name                      = "mail-failed"
  kms_key_arn               = module.kms.arn
  message_retention_seconds = 1209600
  dead_letter_queue         = { create = false }
  redrive_sources           = { emails = module.emails.arn, receipts = module.receipts.arn }
}

module "thumbnails" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "thumbnails"
  encryption  = "aws_key"
}
