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
  region = "us-east-1"
}

provider "aws" {
  alias  = "ireland"
  region = "eu-west-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "email-alerts"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "email-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    CloudWatchAlarms = {
      actions            = ["SNS:Publish"]
      service_principals = ["cloudwatch.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "ses_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"

  application        = "platform"
  environment        = "prod"
  name               = "email"
  tags               = { Team = "platform" }
  suppressed_reasons = ["BOUNCE", "COMPLAINT"]

  virtual_deliverability_manager = {
    enabled                   = true
    engagement_metrics        = false
    optimized_shared_delivery = true
  }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
    disabled      = []
    thresholds    = { bounce_rate = 0.015, complaint_rate = 0.0005 }
  }
}

module "ses_account_settings_ireland" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"
  providers = { aws = aws.ireland }

  application = "platform"
  environment = "prod"
  name        = "email"
}
