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
  alias  = "workload"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

locals {
  account_id = "111122223333"
  region     = "us-east-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms"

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
  }

  key_policy_statements = {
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

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms-alarms"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:${local.region}:${local.account_id}:alarm:*" }
}

module "usage_reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms-reports"
  encryption  = "aws_key"

  policy_statements = {
    SnsWritesReports = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/SMSUsageReports/*"]
      principals        = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }

    SnsReadsBucket = {
      actions           = ["s3:GetBucketLocation", "s3:ListBucket"]
      resource_suffixes = [""]
      principals        = [{ type = "Service", identifiers = ["sns.amazonaws.com"] }]
      conditions        = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "sms_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sms"
  tags        = { Team = "platform" }

  monthly_spend_limit      = 50
  default_sms_type         = "Transactional"
  default_sender_id        = "MyShop"
  usage_report_bucket_name = module.usage_reports.ready.name

  encryption  = "customer_key"
  kms_key_arn = module.kms.arn

  delivery_logs = {
    create                   = true
    success_sample_rate      = 10
    retention_in_days        = 3
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/platform-logs-extra"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alarm_topic.arn
    disabled      = []
    thresholds    = { spend = 40, success_rate = 0.9 }
  }
}

module "sms_settings_workload" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"
  providers = { aws = aws.workload }

  application = "shop"
  environment = "prod"
  name        = "sms"
  encryption  = "aws_key"

  delivery_logs = {
    create = true
    role   = { arn = "arn:aws:iam::444455556666:role/sns-sms-logs" }
  }
}
