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

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }

  key_policy_statements = {
    partner = {
      actions    = ["kms:Decrypt"]
      principals = { AWS = ["arn:aws:iam::444455556666:role/partner"] }
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:kinesis:arn", values = ["arn:aws:kinesis:eu-west-1:111122223333:stream/shop-prod-events"] }]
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

module "app_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "app"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { write-events = { json = module.events.producer_policy_json } }
}

module "report_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "reports"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-events = { json = module.events.reader_policy_json } }
}

module "fraud_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "fraud"
  trusted_services = ["ecs-tasks.amazonaws.com"]
  inline_policies  = { read-events = { json = module.events.consumer_policy_jsons["fraud"] } }
}

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/kinesis?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "events"
  tags                  = { Team = "data" }
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  capacity              = { mode = "provisioned", shards = 4 }
  retention_hours       = 72
  max_record_kib        = 2048
  delete_with_consumers = false
  shard_metrics         = ["IncomingBytes", "WriteProvisionedThroughputExceeded"]

  consumers = {
    fraud   = {}
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/partner"] }
  }

  allow = {
    partner = { principal_arns = ["arn:aws:iam::444455556666:role/partner"], access = "read" }
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = ["get_success"]
    thresholds    = { write_capacity = 70, iterator_age = 3600000 }
  }
}
