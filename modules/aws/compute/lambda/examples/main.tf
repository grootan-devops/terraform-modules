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
  region = "eu-west-1"
}

locals {
  account_id = "111122223333"
  region     = "eu-west-1"
  functions  = "arn:aws:lambda:${local.region}:${local.account_id}:function"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "functions"

  service_principals = merge(
    {
      for name in ["orders", "approval"] : "code-${name}" => {
        service            = "lambda.amazonaws.com"
        actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
        encryption_context = { "aws:lambda:FunctionArn" = "${local.functions}:shop-prod-${name}" }
      }
    },
    {
      for name in ["orders", "approval"] : "logs-${name}" => {
        service            = "logs.${local.region}.amazonaws.com"
        actions            = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
        encryption_context = { "aws:logs:arn" = "arn:aws:logs:${local.region}:${local.account_id}:log-group:/aws/lambda/shop-prod-${name}" }
      }
    },
    {
      filters = {
        service         = "lambda.${local.region}.amazonaws.com"
        actions         = ["kms:Decrypt"]
        source_accounts = [local.account_id]
        source_arns     = ["arn:aws:lambda:${local.region}:${local.account_id}:event-source-mapping:*"]
      }
      alarms = {
        service         = "cloudwatch.amazonaws.com"
        actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
        source_accounts = [local.account_id]
      }
      events = {
        service            = "events.amazonaws.com"
        actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
        encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-on-call" }
      }
    },
  )
}

module "on_call" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "on-call"
  kms_key_arn = module.kms.arn

  publishers = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:shop-prod-*" }

  policy_statements = {
    AlertsSend = {
      actions            = ["sns:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "queue" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application                = "shop"
  environment                = "prod"
  name                       = "new-orders"
  kms_key_arn                = module.kms.arn
  visibility_timeout_seconds = 360
}

module "failed" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "failed-calls"
  kms_key_arn = module.kms.arn
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  tags        = { Team = "orders" }
  description = "Books new orders"

  runtime               = "nodejs24.x"
  handler               = "index.handler"
  architecture          = "arm64"
  memory_size           = 512
  timeout               = 60
  ephemeral_storage     = 1024
  environment_variables = { LOG_LEVEL = "info" }
  secrets               = { payment = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop-prod-payment-a1b2c3" } }

  layers = {
    shared = { s3 = { bucket = "shop-prod-code", key = "layers/shared-1.4.0.zip" }, description = "Shared libraries", accounts = ["444455556666"] }
  }

  reserved_concurrency    = 50
  provisioned_concurrency = 2
  provisioned_scaling = {
    max = 20
    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 5, max = 20 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2 }
    }
  }
  runtime_updates = { mode = "FunctionUpdate" }
  tracing         = true

  network = {
    subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    security_group_ids = ["sg-0123456789abcdef0"]
  }

  file_system = {
    arn  = "arn:aws:elasticfilesystem:eu-west-1:111122223333:access-point/fsap-0123456789abcdef0"
    path = "/mnt/files"
  }

  event_sources = {
    orders = {
      type            = "sqs"
      enabled         = false
      arn             = module.queue.arn
      batch_size      = 20
      window_seconds  = 5
      max_concurrency = 10
      filters         = [jsonencode({ body = { kind = ["order"] } })]
      metrics         = ["EventCount"]
    }
    changes = {
      type       = "dynamodb"
      enabled    = false
      arn        = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-prod-orders/stream/2026-01-01T00:00:00.000"
      start      = "LATEST"
      parallel   = 2
      on_failure = { arn = module.failed.arn }
    }
  }

  async = {
    max_age_seconds = 3600
    retries         = 1
    on_failure      = { arn = module.failed.arn }
  }

  invoke_permissions = {
    partner = { principal = "arn:aws:iam::444455556666:role/checkout" }
  }

  function_url = {
    principals = { website = "arn:aws:iam::111122223333:role/website" }
    cors       = { allow_origins = ["https://shop.example.com"], allow_methods = ["GET", "POST"] }
  }

  release = {
    type           = "canary"
    canary_percent = 10
    wait_minutes   = 15
    alarm_names    = ["shop-prod-orders-lambda-errors"]
    hook_arns      = { smoke = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-smoke" }
  }

  deployer = {
    principal_arns = { pipeline = "arn:aws:iam::111122223333:role/gitlab-runner" }
    artifacts      = { bucket_arn = "arn:aws:s3:::shop-prod-code" }
  }

  kms_key_arn = module.kms.arn
  logs        = { retention_in_days = 30, app_level = "INFO", system_level = "WARN" }

  inline_policies = {
    read-prices = jsonencode({
      Version   = "2012-10-17"
      Statement = [{ Effect = "Allow", Action = "dynamodb:GetItem", Resource = "arn:aws:dynamodb:eu-west-1:111122223333:table/shop-prod-prices" }]
    })
  }

  alarms = {
    create        = true
    sns_topic_arn = module.on_call.arn
    disabled      = ["throttles"]
    thresholds    = { errors = 5 }
  }
}

module "approval" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "approval"
  runtime     = "python3.14"
  handler     = "approval.handler"
  kms_key_arn = module.kms.arn

  code = {
    managed_by = "terraform"
    s3         = { bucket = "shop-prod-code", key = "approval/2.0.1.zip" }
  }

  durable = { execution_timeout = 604800, retention_days = 30 }
  alerts  = { failed = { sns_topic_arn = module.on_call.arn } }
}
