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

provider "aws" {
  alias  = "spare"
  region = "eu-central-1"
}

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "backup"
  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-backup-alerts" }
    }
  }
}

module "kms_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "backup-spare"

}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "backup-alerts"
  kms_key_arn = module.kms.arn
  publishers  = { alarms = "arn:aws:cloudwatch:eu-west-1:111122223333:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "spare_vault" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"
  providers = { aws = aws.spare }

  application = "shop"
  environment = "prod"
  name        = "spare"
  kms_key_arn = module.kms_spare.arn
}

module "reports" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "backup-reports"
  encryption  = "aws_key"

  policy_statements = {
    BackupReports = {
      actions           = ["s3:PutObject"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "AWS", identifiers = [module.backup.reports_role_arn] }]
      conditions        = [{ test = "StringEquals", variable = "s3:x-amz-acl", values = ["bucket-owner-full-control"] }]
    }
  }
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "main"
  kms_key_arn = module.kms.arn
  timezone    = "Europe/Berlin"

  lock = { min_days = 7, max_days = 2555 }

  plans = {
    databases = {
      schedules = {
        daily      = { continuous = true, copy_to = { spare = { vault_arn = module.spare_vault.arn, keep_days = 14 } } }
        air_gapped = { at = "11:00", air_gapped = true }
        monthly    = { every = "month", at = "19:00", keep_days = 365, cold_after_days = 30 }
      }
      resources = { tags = { Backup = "database" } }
    }

    files = {
      schedules = { weekly = { every = "week", on_weekday = "SAT", keep_days = 90 } }
      resources = { arns = ["arn:aws:elasticfilesystem:*:*:file-system/*"] }
    }
  }

  air_gapped_vault = { min_days = 7, max_days = 35 }
  reports          = { bucket_name = module.reports.name }

  restore_tests = {
    orders = { resource_type = "DynamoDB", every = "month" }
  }

  alarms = { create = true, sns_topic_arn = module.alerts.arn }
  alerts = { changes = { sns_topic_arn = module.alerts.arn, events = ["copy_failed", "vault_changed"] } }
}
