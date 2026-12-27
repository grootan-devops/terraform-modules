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
  name        = "config"
  service_principals = {
    config = {
      service         = "config.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = ["111122223333"]
    }

    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:aws:sns:eu-west-1:111122223333:shop-prod-config-alerts" }
    }
  }
}

module "history" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = "shop"
  environment  = "prod"
  name         = "config-history"
  kms_key_arn  = module.kms.arn
  log_delivery = ["config"]
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "config-alerts"
  kms_key_arn = module.kms.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = ["111122223333"] }]
    }
  }
}

module "repair_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application      = "shop"
  environment      = "prod"
  name             = "config-repair"
  trusted_services = ["ssm.amazonaws.com"]
  trust_conditions = { "ssm.amazonaws.com" = { source_accounts = ["111122223333"] } }

  inline_policies = {
    repair = {
      statements = {
        Versioning = {
          actions   = ["s3:GetBucketVersioning", "s3:PutBucketVersioning"]
          resources = ["arn:aws:s3:::*"]
        }
      }
    }
  }
}

module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application    = "shop"
  environment    = "prod"
  name           = "main"
  bucket_name    = module.history.ready.name
  kms_key_arn    = module.kms.arn
  retention_days = 365

  recording = {
    every                = "change"
    day_types            = ["AWS::EC2::NetworkInterface"]
    snapshot_every_hours = 24
  }

  resources = {
    s3         = { disabled_rules = ["s3-bucket-mfa-delete-enabled", "s3-bucket-cross-region-replication-enabled"] }
    rds        = {}
    iam        = { parameters = { "access-keys-rotated" = { maxAccessKeyAge = "60" } } }
    kms        = {}
    cloudtrail = {}
    tags       = { parameters = { "required-tags" = { tag1Key = "Application", tag2Key = "Environment" } } }
    ec2        = { parameters = { "desired-instance-type" = { instanceType = "t4g.small,m8g.large" } } }
  }

  rules = {
    table-recovery = {
      description    = "Every table can go back in time"
      resource_types = ["AWS::DynamoDB::Table"]
      policy         = <<-GUARD
        rule recovery when resourceType == "AWS::DynamoDB::Table" {
          supplementaryConfiguration.ContinuousBackupsDescription.pointInTimeRecoveryDescription.pointInTimeRecoveryStatus == "ENABLED"
        }
      GUARD
    }

    stack-protection = { managed_rule = "CLOUDFORMATION_TERMINATION_PROTECTION_CHECK" }
  }

  remediations = {
    s3-bucket-versioning-enabled = {
      document           = "AWS-ConfigureS3BucketVersioning"
      role_arn           = module.repair_role.arn
      resource_parameter = "BucketName"
      parameters         = { VersioningState = "Enabled" }
    }
  }

  aggregator = { account_ids = ["111122223333", "444455556666"] }

  alerts = { team = { sns_topic_arn = module.alerts.arn } }
}
