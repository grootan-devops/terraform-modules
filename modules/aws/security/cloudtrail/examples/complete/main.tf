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
  name        = "trail"
  service_principals = {
    trail = {
      service     = "cloudtrail.amazonaws.com"
      actions     = ["kms:GenerateDataKey", "kms:Decrypt", "kms:DescribeKey"]
      source_arns = ["arn:aws:cloudtrail:eu-west-1:111122223333:trail/shop-prod-main"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-trail-alerts" }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.eu-west-1.amazonaws.com"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:logs:arn", values = ["arn:aws:logs:eu-west-1:111122223333:log-group:/aws/cloudtrail/shop-prod-*"] }]
    }
  }
}

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "trail-files"
  kms_key_arn  = module.kms.arn
  log_delivery = ["cloudtrail"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "trail-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "main"
  bucket_name       = module.files.ready.name
  kms_key_arn       = module.kms.arn
  management_events = { exclude = ["rds_data"] }
  insights          = ["error_rate"]

  data_events = {
    customer-files = { type = "AWS::S3::Object", arns = ["arn:aws:s3:::shop-prod-customer-files/"] }
    order-changes  = { type = "AWS::DynamoDB::Table", arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], only = "write" }
  }

  network_events = {
    s3 = { service = "s3.amazonaws.com" }
  }

  logs   = { create = true, retention_in_days = 3 }
  alerts = { security = { sns_topic_arn = module.alerts.arn, events = ["trail_changed", "root_used", "login_without_mfa", "key_deletion"] } }
}
