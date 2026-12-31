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

  accept_copies_from   = { finance = { account_id = "444455556666" } }
  stop_manual_deletion = true
  force_delete         = false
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
  tags        = { Team = "platform" }
  encryption  = "customer_key"
  kms_key_arn = module.kms.arn
  timezone    = "Europe/Berlin"

  lock       = { min_days = 7, max_days = 2555 }
  may_delete = ["arn:aws:iam::111122223333:role/break-glass"]

  plans = {
    databases = {
      schedules = {
        daily      = { continuous = true, copy_to = { spare = { vault_arn = module.spare_vault.arn, keep_days = 14 } } }
        air_gapped = { at = "11:00", air_gapped = true }
        monthly    = { every = "month", at = "19:00", keep_days = 365, cold_after_days = 30 }
      }
      resources = { tags = { Backup = "database" }, except_tags = { Environment = "test" } }
    }

    files = {
      schedules = { weekly = { every = "week", on_weekday = "SAT", keep_days = 90 } }
      resources = { arns = ["arn:aws:elasticfilesystem:*:*:file-system/*"] }
    }

    buckets = {
      schedules = { daily = { at = "01:00", keep_days = 35 } }
      resources = { tags = { Backup = "bucket" } }
    }

    servers = {
      schedules = { daily = { at = "23:00", keep_days = 14, continuous = false } }
      resources = { tags_like = { Backup = "server*" } }
    }
  }

  air_gapped_vault = { min_days = 7, max_days = 35 }
  audit            = { keep_days = 7, last_backup_hours = 26, locked = true, only_tags = { Backup = "database" } }

  reports = {
    bucket_name = module.reports.name
    about       = ["backups", "copies", "restores", "compliance"]
    regions     = ["eu-west-1", "eu-central-1"]
  }

  restore_tests = {
    orders = { resource_type = "DynamoDB", every = "month", tags = { Critical = "yes" }, continuous = true }
  }

  legal_holds = {
    case-2026-17 = {
      title         = "Case 2026-17"
      description   = "Asked for by the legal team, ticket LEGAL-17"
      resource_arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/shop-prod-orders"]
      made_between  = { from = "2026-01-01", to = "2026-06-30" }
    }

    tax-audit = {
      description = "Tax audit of 2025, until the letter of the tax office"
      vault_names = ["shop-prod-main", "shop-prod-main-air-gapped"]
    }
  }

  include_s3   = true
  windows_vss  = true
  malware_scan = { scanner_role_arn = "arn:aws:iam::111122223333:role/backup-malware-scan", resource_types = ["EC2", "S3"] }

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/backup-keys-of-databases"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

  alarms = { create = true, sns_topic_arn = module.alerts.arn }
  alerts = { changes = { sns_topic_arn = module.alerts.arn, events = ["copy_failed", "vault_changed"] } }
}

module "warehouse_plans" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "warehouse"
  encryption     = "aws_key"
  existing_vault = { arn = "arn:aws:backup:eu-west-1:111122223333:backup-vault:Default" }
  role           = { arn = "arn:aws:iam::111122223333:role/company-backup" }

  plans = {
    daily = { resources = { tags = { Backup = "warehouse" } } }
  }
}
