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
  alias  = "europe"
  region = "eu-west-1"
}

locals {
  account_id        = "111122223333"
  organization_arn  = "arn:aws:organizations::111122223333:organization/o-a1b2c3d4e5"
  export_bucket_arn = "arn:aws:s3:::example-storage-lens-reports"
  costs_dashboard   = "arn:aws:s3:us-east-1:111122223333:storage-lens/platform-prod-s3-costs"
  topic_arn         = "arn:aws:sns:us-east-1:111122223333:platform-prod-s3-alerts"
  europe_table_key  = "arn:aws:kms:eu-west-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  extra_policy_arn  = "arn:aws:iam::111122223333:policy/lake-formation-extra"
  role_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"
}

module "exports_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "storage-lens"
  description = "Storage Lens exports."

  service_principals = {
    storage_lens = {
      service         = "storage-lens.s3.amazonaws.com"
      actions         = ["kms:GenerateDataKey"]
      source_accounts = [local.account_id]
      source_arns     = [local.costs_dashboard]
    }

    table_export = {
      service         = "systemtables.s3.amazonaws.com"
      actions         = ["kms:DescribeKey", "kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }

  key_policy_statements = {
    table_maintenance = {
      principals = { Service = ["maintenance.s3tables.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{
        test     = "StringLike"
        variable = "kms:EncryptionContext:aws:s3:arn"
        values   = ["arn:aws:s3tables:us-east-1:111122223333:bucket/aws-s3/*"]
      }]
    }
  }
}

module "alerts_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3-alerts"
  description = "Alerts about S3 account settings."

  service_principals = {
    sns = {
      service            = "sns.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts    = [local.account_id]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }
}

module "alerts_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3-alerts"
  kms_key_arn = module.alerts_key.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }
}

module "s3_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "s3"
  tags        = { Team = "platform" }

  block_public_access = {
    block_public_acls       = true
    block_public_policy     = true
    ignore_public_acls      = true
    restrict_public_buckets = true
  }

  storage_lens = {
    all = {
      enabled = true
      tier    = "free"
    }

    costs = {
      tier             = "advanced"
      advanced_metrics = ["activity", "cost_optimization", "data_protection", "performance", "status_code"]
      prefix_metrics = {
        min_storage_bytes_percentage = 1
        max_depth                    = 5
        delimiter                    = "/"
      }
      include = { regions = ["us-east-1", "eu-west-1"] }
      export = {
        bucket = {
          arn        = local.export_bucket_arn
          account_id = local.account_id
          prefix     = "lens"
          format     = "Parquet"
        }
        table      = true
        cloudwatch = true
      }

      all_prefixes_export = {
        bucket    = { arn = local.export_bucket_arn, prefix = "lens/all-prefixes" }
        table     = true
        delimiter = "/"
      }
    }

    organization = {
      organization = { arn = local.organization_arn }
      exclude      = { regions = ["ap-south-1"] }
    }
  }

  encryption  = "customer_key"
  kms_key_arn = module.exports_key.arn

  s3_tables_catalog = {
    create                 = true
    external_engine_access = false
  }

  access_grants = {
    create              = true
    identity_center_arn = "arn:aws:sso:::instance/ssoins-1234567890abcdef"
    account_ids         = ["444455556666"]
  }

  alerts = {
    public-access = {
      sns_topic_arn = module.alerts_topic.arn
      events        = ["changed", "removed"]
      enabled       = true
    }
  }
}

module "s3_account_settings_europe" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"
  providers = { aws = aws.europe }

  application = "platform"
  environment = "prod"
  name        = "s3"

  block_public_access = null

  s3_tables_catalog = {
    create                 = true
    external_engine_access = true

    lake_formation = {
      create                   = true
      kms_key_arns             = { analytics = local.europe_table_key }
      managed_policy_arns      = [local.extra_policy_arn]
      permissions_boundary_arn = local.role_boundary_arn
    }
  }
}
