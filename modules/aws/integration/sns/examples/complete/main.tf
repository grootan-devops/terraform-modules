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
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arns = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-*"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "messages"

  service_principals = {
    sns = {
      service         = "sns.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }

    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }

    bucket = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    events = {
      principals = { Service = ["events.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:sns:topicArn", values = [local.topic_arns] }]
    }

    delivery-logs = {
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
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application          = "shop"
  environment          = "prod"
  name                 = "orders"
  tags                 = { Team = "orders" }
  encryption           = "customer_key"
  kms_key_arn          = module.kms.arn
  display_name         = "Shop orders"
  maximum_message_size = 262144
  tracing              = "Active"

  publishers = {
    alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*"
    bucket = module.uploads.arn
  }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    PartnerSubscribes = {
      actions        = ["SNS:Subscribe"]
      aws_principals = ["arn:aws:iam::444455556666:root"]
      conditions     = [{ test = "StringEquals", variable = "sns:Protocol", values = ["sqs"] }]
    }

    OrganizationPublishes = {
      actions        = ["SNS:Publish"]
      aws_principals = ["*"]
      conditions     = [{ test = "StringEquals", variable = "aws:PrincipalOrgID", values = ["o-a1b2c3d4e5"] }]
    }
  }

  https_delivery = {
    retries           = 50
    no_delay_retries  = 3
    min_delay_retries = 2
    max_delay_retries = 35
    min_delay_seconds = 1
    max_delay_seconds = 60
    backoff           = "exponential"
    max_per_second    = 10
    content_type      = "application/json"
    allow_overrides   = true
  }

  subscriptions = {
    shipping = {
      protocol              = "sqs"
      endpoint_arn          = module.shipping.ready_arn
      dead_letter_queue_arn = module.undelivered.ready_arn
      raw_message_delivery  = true
      filter_policy         = jsonencode({ order = { status = ["paid", "cancelled"] } })
      filter_policy_scope   = "MessageBody"
    }

    chat = {
      endpoint_arn          = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-chat"
      dead_letter_queue_arn = module.undelivered.ready_arn
      filter_policy         = jsonencode({ priority = ["high"] })
    }

    reports-hongkong = {
      protocol      = "lambda"
      endpoint_arn  = "arn:aws:lambda:ap-east-1:111122223333:function:shop-prod-reports:live"
      sns_principal = "sns.ap-east-1.amazonaws.com"
    }

    archive = {
      protocol             = "firehose"
      endpoint_arn         = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-orders"
      raw_message_delivery = true
    }

    warehouse = {
      protocol                   = "https"
      endpoint                   = "https://warehouse.example.com/orders"
      dead_letter_queue_arn      = module.undelivered.ready_arn
      raw_message_delivery       = true
      auto_confirm               = true
      confirm_timeout_in_minutes = 5

      https_delivery = {
        retries           = 10
        min_delay_seconds = 5
        max_delay_seconds = 120
        backoff           = "geometric"
        max_per_second    = 5
        content_type      = "application/xml"
      }
    }
  }

  firehose_role = {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-firehose-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
  }

  delivery_logs = {
    create                   = true
    types                    = ["firehose", "https", "lambda", "sqs"]
    success_sample_rate      = 10
    retention_in_days        = 3
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-logs-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/shop-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.operations.arn
    disabled      = ["invalid_attributes"]
    thresholds    = { notifications_failed = 5, messages_published = 10000 }
  }
}

module "operations" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "operations"
  kms_key_arn  = module.kms.arn
  display_name = "Shop alarms"
  publishers   = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  subscriptions = {
    team        = { protocol = "email", endpoint = "operations@example.com" }
    ticket-tool = { protocol = "email-json", endpoint = "tickets@example.com" }
    on-call     = { protocol = "sms", endpoint = "+14155550100" }
  }
}

module "payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "payments"
  kms_key_arn = module.kms.arn

  fifo = {
    enabled                     = true
    content_based_deduplication = true
    throughput_scope            = "MessageGroup"
    archive_retention_days      = 7
  }

  subscriptions = {
    ledger = {
      protocol             = "sqs"
      endpoint_arn         = module.ledger.ready_arn
      raw_message_delivery = true
      replay               = { from = "2026-10-01T10:00:00.000Z" }
    }
  }
}

module "internal" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "internal"
  encryption  = "aws_key"

  subscriptions = {
    audit = {
      protocol     = "firehose"
      endpoint_arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/shop-prod-audit"
    }
  }

  firehose_role = {
    role = { arn = "arn:aws:iam::111122223333:role/shop-sns-to-firehose" }
  }
}

module "shipping" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "shipping"
  kms_key_arn = module.kms.arn
  producers   = { orders = module.orders.arn }
}

module "undelivered" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "undelivered-orders"
  kms_key_arn = module.kms.arn
  producers   = { orders = module.orders.arn }
}

module "ledger" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "ledger"
  fifo        = true
  kms_key_arn = module.kms.arn
  producers   = { payments = module.payments.arn }
}

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "uploads"
  kms_key_arn = module.kms.arn

  notifications = {
    topics = { orders = { arn = module.orders.ready_arn, prefix = "orders/" } }
  }
}

module "website_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "website"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    send-orders = { json = module.orders.publisher_policy_json }
  }
}

resource "aws_xray_resource_policy" "sns" {
  policy_name = "shop-prod-sns"

  policy_document = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "SnsSendsTraces"
      Effect    = "Allow"
      Principal = { Service = "sns.amazonaws.com" }
      Action    = ["xray:PutTraceSegments", "xray:GetSamplingRules", "xray:GetSamplingTargets"]
      Resource  = "*"
      Condition = {
        StringEquals = { "aws:SourceAccount" = local.account_id }
        StringLike   = { "aws:SourceArn" = local.topic_arns }
      }
    }]
  })
}

resource "aws_sns_topic_subscription" "partner" {
  provider = aws.partner

  topic_arn = module.orders.ready_arn
  protocol  = "sqs"
  endpoint  = "arn:aws:sqs:us-east-1:444455556666:partner-orders"
}
