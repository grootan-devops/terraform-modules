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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:DescribeKey", "kms:Encrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:ReEncryptFrom", "kms:ReEncryptTo"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/kinesisfirehose/shop-prod-events"] }]
    }

    s3tables-maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:aws:s3:arn", values = ["arn:aws:s3tables:eu-west-1:111122223333:bucket/shop-prod-lake/*"] }]
    }

    alarms = {
      principals = { Service = ["cloudwatch.amazonaws.com"] }
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "failed" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events-failed"
  kms_key_arn = module.kms.arn
  retention   = { delete_after_days = 90 }
}

module "lake" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/table?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lake"
  kms_key_arn = module.kms.arn
  namespaces  = { bronze = {} }

  tables = {
    events = {
      namespace = "bronze"
      schema = [
        { name = "id", type = "string", required = true },
        { name = "kind", type = "string" },
        { name = "happened_at", type = "timestamp" },
      ]
    }
    clicks = {
      namespace = "bronze"
      schema    = [{ name = "id", type = "string", required = true }, { name = "page", type = "string" }]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "events"
  tags        = { Team = "data" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  bucket = {
    arn         = module.failed.arn
    kms_key_arn = module.kms.arn
    error_path  = "events/!{firehose:error-output-type}/!{timestamp:yyyy/MM/dd}/"
  }

  destination = {
    iceberg = {
      table_bucket_arn = module.lake.arn
      kms_key_arn      = module.kms.arn
      append_only      = true
      tables = {
        events = { database = "bronze", table = "events" }
        clicks = { database = "bronze", table = "clicks", error_path = "events/clicks/" }
      }
      route = { database = "\"bronze\"", table = "if .kind == \"click\" then \"clicks\" else \"events\" end" }
    }
  }

  buffer        = { seconds = 60, megabytes = 64 }
  retry_seconds = 600

  processing = {
    lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-prod-clean-events:live", megabytes = 2, seconds = 30, retries = 2 }
  }

  error_logs = { create = true, retention_in_days = 7 }

  delivery_role = {
    managed_policy_arns      = []
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["throttled"]
    thresholds    = { delivery_late = 1200 }
  }
}

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]

  inline_policies = {
    send-events = { json = module.events.producer_policy_json }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"
  kms_key_arn = module.kms.arn
  bucket      = { arn = module.failed.arn }

  stream_source = {
    kinesis = {
      stream_arn  = "arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-orders"
      kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"
    }
  }

  destination = {
    s3 = {
      path         = "orders/country=!{partitionKeyFromQuery:country}/day=!{timestamp:yyyy-MM-dd}/"
      time_zone    = "Europe/Berlin"
      partition_by = { country = ".country" }
      format       = { type = "parquet", database = "shop", table = "orders", dots_to_underscores = true }
    }
  }

  processing    = { split_json = true }
  keep_original = { path = "orders-original/" }
}

module "waf_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/firehose?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "waf-logs"
  stream_name = "aws-waf-logs-shop-prod"
  encryption  = "aws_key"
  bucket      = { arn = module.failed.arn, kms_key_arn = module.kms.arn }

  destination = {
    https = {
      url        = "https://aws-kinesis-http-intake.logs.datadoghq.eu/v1/input"
      name       = "Datadog"
      secret     = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:shop/datadog-AbCdEf", kms_key_arn = module.kms.arn }
      attributes = { env = "prod" }
    }
  }
}
