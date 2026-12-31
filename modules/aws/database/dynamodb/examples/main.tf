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
  alias  = "ireland"
  region = "eu-west-1"
}

locals {
  account_id      = "111122223333"
  partner_account = "444455556666"
  organization_id = "o-a1b2c3d4e5"
  region          = "us-east-1"
  topic_arn       = "arn:aws:sns:${local.region}:${local.account_id}:shop-prod-table-alerts"

  key_policy_statements = {
    other-accounts-use-the-table = {
      principals = { AWS = ["*"] }
      actions    = ["kms:Decrypt"]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "StringEquals", variable = "kms:EncryptionContext:aws:dynamodb:tableName", values = ["shop-prod-orders"] },
      ]
    }
  }
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "tables"
  key_policy_statements = local.key_policy_statements

  service_principals = {
    cloudwatch = {
      service            = "cloudwatch.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "kms_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.ireland }

  application           = "shop"
  environment           = "prod"
  name                  = "tables"
  key_policy_statements = local.key_policy_statements
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "table-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    AlarmsAndEvents = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com", "events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "orders"
  tags                = { Team = "orders" }
  table_class         = "STANDARD"
  encryption          = "customer_key"
  kms_key_arn         = module.kms.arn
  deletion_protection = true
  partition_key       = { name = "customer_id" }
  sort_key            = { name = "ordered_at", type = "N" }

  global_indexes = {
    by-state = {
      partition_keys  = [{ name = "country" }, { name = "state" }]
      sort_keys       = [{ name = "ordered_at", type = "N" }]
      attributes      = ["email", "total"]
      max_read_units  = 1000
      max_write_units = 1000
    }
  }

  local_indexes = {
    by-total = { sort_key = { name = "total", type = "N" }, attributes = [] }
  }

  capacity               = { mode = "on_demand", max_read_units = 2000, max_write_units = 1000 }
  ttl                    = { attribute_name = "delete_after", enabled = true }
  point_in_time_recovery = { enabled = true, days = 35 }

  replicas = {
    eu-west-1 = { kms_key_arn = module.kms_ireland.arn, deletion_protection = true, point_in_time_recovery = true }
  }

  stream = {
    view_type   = "NEW_AND_OLD_IMAGES"
    reader_arns = { partner = "arn:aws:iam::${local.partner_account}:role/order-events" }
  }

  kinesis_stream = {
    arn            = "arn:aws:kinesis:${local.region}:${local.account_id}:stream/shop-prod-changes"
    time_precision = "MICROSECOND"
  }

  reader_arns = { reports = "arn:aws:iam::${local.partner_account}:role/reports" }
  writer_arns = { returns = "arn:aws:iam::${local.partner_account}:role/returns" }

  policy_statements = {
    OrganizationReads = {
      effect     = "Allow"
      actions    = ["dynamodb:GetItem", "dynamodb:Query"]
      principals = [{ type = "AWS", identifiers = ["*"] }]
      conditions = [
        { test = "StringEquals", variable = "aws:PrincipalOrgID", values = [local.organization_id] },
        { test = "StringEquals", variable = "aws:PrincipalTag/Team", values = ["reporting"] },
      ]
    }
  }

  contributor_insights = { enabled = true, mode = "THROTTLED_KEYS", indexes = ["by-state"] }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["system_errors"]
    thresholds    = { replication_delay = 30000 }
  }

  alerts = {
    problems = {
      sns_topic_arn = module.alerts.arn
      events        = ["backup_changed", "deleted", "policy_changed"]
      enabled       = true
    }
  }
}

module "sessions" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "sessions"
  encryption    = "aws_key"
  partition_key = { name = "session_id" }

  global_indexes = {
    by-user = { partition_keys = [{ name = "user_id" }], read_units = 20, write_units = 50 }
  }

  capacity = {
    mode  = "provisioned"
    write = { min = 10, max = 50, target_percent = 70, wait_after_adding_seconds = 0, wait_after_removing_seconds = 300 }

    read = {
      min            = 20
      max            = 400
      target_percent = 70

      schedules = {
        morning = { expression = "cron(0 7 ? * MON-FRI *)", timezone = "Europe/Berlin", min = 100, max = 400 }
        evening = { expression = "cron(0 20 * * ? *)", timezone = "Europe/Berlin", min = 20, max = 100 }
        sale    = { expression = "cron(0 6 * * ? *)", timezone = "Europe/Berlin", min = 200, max = 400, start_time = "2027-11-20T00:00:00Z", end_time = "2027-12-01T00:00:00Z" }
      }
    }
  }
}

module "payments" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application        = "shop"
  environment        = "prod"
  name               = "payments"
  kms_key_arn        = module.kms.arn
  partition_key      = { name = "payment_id" }
  replicas           = { eu-west-1 = { kms_key_arn = module.kms_ireland.arn } }
  strong_consistency = { witness_region = "eu-west-2" }

  items = {
    test-payment = jsonencode({ payment_id = "test", provider = "demo", currencies = ["EUR", "USD"], enabled = true })
  }
}

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "products"
  table_name    = "shop-product-list"
  kms_key_arn   = module.kms.arn
  partition_key = { name = "product_id" }

  import_from_s3 = {
    bucket        = "shop-prod-imports"
    key_prefix    = "products/"
    bucket_owner  = local.account_id
    format        = "CSV"
    compression   = "GZIP"
    csv_delimiter = ";"
  }
}

module "orders_of_monday" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application   = "shop"
  environment   = "prod"
  name          = "orders-of-monday"
  kms_key_arn   = module.kms.arn
  partition_key = { name = "customer_id" }

  restore = {
    table_arn = "arn:aws:dynamodb:${local.region}:${local.account_id}:table/shop-prod-old-orders"
    date_time = "2026-12-21T08:00:00Z"
  }
}

module "orders_app" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "orders-app"
  trusted_services = ["lambda.amazonaws.com"]

  inline_policies = {
    read-orders  = { json = module.orders.reader_policy_json }
    write-orders = { json = module.orders.writer_policy_json }
    read-changes = { json = module.orders.stream_reader_policy_json }
  }
}

output "orders" {
  description = "What the app needs: the name in its own Region, and the stream for its event source."
  value = {
    name       = module.orders.name
    stream_arn = module.orders.stream_arn
    ireland    = module.orders.replica_arns["eu-west-1"]
  }
}
