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

  aws_layers = {
    insights            = "arn:aws:lambda:eu-west-1:580247275435:layer:LambdaInsightsExtension-Arm64:31"
    application_signals = "arn:aws:lambda:eu-west-1:444455556666:layer:opentelemetry-js:5"
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "functions"

  service_principals = merge(
    {
      for name in ["orders", "approval", "clicks", "tenants"] : "code-${name}" => {
        service            = "lambda.amazonaws.com"
        actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
        encryption_context = { "aws:lambda:FunctionArn" = "${local.functions}:shop-prod-${name}" }
      }
    },
    {
      for name in ["orders", "approval", "clicks", "tenants"] : "logs-${name}" => {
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
    shared = { s3 = { bucket = "shop-prod-code", key = "layers/shared-1.4.0.zip" }, description = "Shared libraries", accounts = ["444455556666"], keep_old_versions = true }
  }

  layer_arns                    = ["arn:aws:lambda:eu-west-1:444455556666:layer:tools:7"]
  insights_layer_arn            = local.aws_layers.insights
  application_signals_layer_arn = local.aws_layers.application_signals
  code_signing_config_arn       = "arn:aws:lambda:eu-west-1:111122223333:code-signing-config:csc-0123456789abcdef0"
  alias                         = { name = "live", description = "What the shop calls" }

  reserved_concurrency    = 50
  provisioned_concurrency = 2
  provisioned_scaling = {
    max                         = 20
    wait_after_removing_seconds = 300
    schedules = {
      morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 5, max = 20 }
      evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 2, max = 2 }
      sale    = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 15, max = 20, start_time = "2027-11-20T00:00:00Z", end_time = "2027-12-01T00:00:00Z" }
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
    alerts         = { team = { sns_topic_arn = module.on_call.arn, kms_key_arn = module.kms.arn } }
    hook_arns      = { smoke = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-smoke" }
  }

  deployer = {
    principal_arns = { pipeline = "arn:aws:iam::111122223333:role/gitlab-runner" }
    artifacts      = { bucket_arn = "arn:aws:s3:::shop-prod-code" }
  }

  kms_key_arn = module.kms.arn
  logs        = { retention_in_days = 30, app_level = "INFO", system_level = "WARN" }

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/read-catalog"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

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

module "clicks" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "clicks"
  runtime     = "java25"
  handler     = "com.example.Clicks::handleRequest"
  memory_size = 4096
  kms_key_arn = module.kms.arn

  code = {
    managed_by = "terraform"
    s3         = { bucket = "shop-prod-code", key = "clicks/3.1.0.jar" }
  }

  capacity_provider = {
    arn             = "arn:aws:lambda:eu-west-1:111122223333:capacity-provider:shop-prod-servers"
    max_concurrency = 32
    min_copies      = 2
    max_copies      = 10
  }

  event_sources = {
    clicks = {
      type              = "msk"
      arn               = "arn:aws:kafka:eu-west-1:111122223333:cluster/shop-prod/0a1b2c3d-1111-4111-8111-000000000001-1"
      topic             = "clicks"
      consumer_group_id = "shop-prod-clicks"
      pollers           = { min = 1, max = 5 }
      on_failure        = { arn = module.failed.arn }

      schema_registry = {
        uri      = "arn:aws:glue:eu-west-1:111122223333:registry/shop-prod"
        validate = ["VALUE"]
        format   = "SOURCE"
      }
    }
  }
}

module "tenants" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "tenants"
  runtime          = "python3.14"
  kms_key_arn      = module.kms.arn
  tenant_isolation = true

  code = {
    managed_by = "terraform"
    s3         = { bucket = "shop-prod-code", key = "tenants/1.0.0.zip" }
  }

  invocation = {
    input     = jsonencode({ job = "prepare" })
    triggers  = { version = "1.0.0" }
    tenant_id = "blue"
  }
}

module "vpn_check" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda?ref=<version>"

  application     = "shop"
  environment     = "prod"
  name            = "vpn-check"
  function_name   = "AWSClientVPN-shop-prod-check"
  runtime         = "python3.14"
  encryption      = "aws_key"
  snap_start      = true
  allow_recursion = false

  resource_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::444455556666:role/vpn-tests" }
      Action    = "lambda:InvokeFunction"
      Resource  = "${local.functions}:AWSClientVPN-shop-prod-check:live"
    }]
  })
}
