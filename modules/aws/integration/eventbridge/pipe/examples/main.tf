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
  account_id = "111122223333"
  region     = "us-east-1"
  topic_arn  = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-pipe-alarms"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "pipes"

  key_policy_statements = {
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

    events-in-logs = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [
        { test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:aws:logs:${local.region}:${local.account_id}:*"] },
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
  name        = "pipe-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "orders_queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "new-orders"
  kms_key_arn = module.kms.arn
}

module "failed_changes" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "failed-changes"
  kms_key_arn = module.kms.arn
}

module "orders_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "orders"
  description            = "Orders from the queue to the event bus, with the data of the customer."
  tags                   = { Team = "orders" }
  encryption             = "customer_key"
  kms_key_arn            = module.kms.arn
  connected_kms_key_arns = { queue = module.kms.arn }
  paused                 = false

  event_source = {
    arn                  = module.orders_queue.arn
    batch_size           = 10
    batch_window_seconds = 5

    filters = [
      jsonencode({ body = { kind = ["order"] } }),
      jsonencode({ body = { total = [{ numeric = [">", 500] }] } }),
    ]
  }

  enrichment = {
    arn      = "arn:aws:lambda:${local.region}:${local.account_id}:function:add-customer:live"
    template = "{\"order\": <$.body>}"
  }

  target = {
    arn      = "arn:aws:events:${local.region}:${local.account_id}:event-bus/shop-prod-legacy"
    template = "{\"order\": <$.order>, \"customer\": <$.customer>}"

    event = {
      source      = "com.example.orders"
      detail_type = "OrderPlaced"
    }
  }

  managed_policy_arns      = ["arn:aws:iam::${local.account_id}:policy/read-schemas"]
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/boundary"

  pipe_logs = {
    create                 = true
    level                  = "INFO"
    include_execution_data = true
    retention_in_days      = 3
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = ["partially_failed"]
    thresholds    = { failed = 5 }
  }
}

module "stock_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application            = "shop"
  environment            = "prod"
  name                   = "stock-report"
  kms_key_arn            = module.kms.arn
  connected_kms_key_arns = { failed = module.kms.arn }

  event_source = {
    arn     = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-stock/stream/2026-12-24T00:00:00.000"
    filters = [jsonencode({ eventName = ["MODIFY"], dynamodb = { NewImage = { amount = { N = ["0"] } } } })]

    stream = {
      starting_position    = "TRIM_HORIZON"
      retry                = { max_attempts = 10, max_age_seconds = 43200 }
      split_failed_batches = true
      parallel_batches     = 2
      dead_letter_queue    = { arn = module.failed_changes.arn }
    }
  }

  target = {
    arn = "arn:aws:ecs:${local.region}:${local.account_id}:cluster/shop-prod"

    task = {
      task_definition_arn = "arn:aws:ecs:${local.region}:${local.account_id}:task-definition/shop-prod-stock-report"
      count               = 1
      propagate_tags      = true
      managed_tags        = true
      launch_type         = "FARGATE"
      subnet_ids          = ["subnet-0a1b2c3d4e5f60718", "subnet-0a1b2c3d4e5f60719"]
      security_group_ids  = ["sg-0a1b2c3d4e5f60718"]

      role_arns = {
        execution = "arn:aws:iam::${local.account_id}:role/shop-prod-stock-report-execution"
        task      = "arn:aws:iam::${local.account_id}:role/shop-prod-stock-report-task"
      }

      containers = {
        report = { environment = { PRODUCT = "$.dynamodb.Keys.id.S" } }
      }
    }
  }
}

module "clicks_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "clicks"
  encryption  = "aws_key"
  role        = { arn = "arn:aws:iam::${local.account_id}:role/clicks-pipe" }

  event_source = {
    batch_size           = 500
    batch_window_seconds = 60

    kafka = {
      topic              = "clicks"
      starting_position  = "LATEST"
      consumer_group_id  = "shop-prod-clicks"
      bootstrap_servers  = ["kafka-1.example.com:9096", "kafka-2.example.com:9096"]
      subnet_ids         = ["subnet-0a1b2c3d4e5f60718", "subnet-0a1b2c3d4e5f60719"]
      security_group_ids = ["sg-0a1b2c3d4e5f60718"]
      ca_secret_arn      = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-kafka-ca-AbCdEf"
    }

    login = {
      type       = "scram_512"
      secret_arn = "arn:aws:secretsmanager:${local.region}:${local.account_id}:secret:shop-prod-kafka-AbCdEf"
    }
  }

  target = {
    arn      = "arn:aws:firehose:${local.region}:${local.account_id}:deliverystream/shop-prod-clicks"
    template = "<$.value>"
  }
}
