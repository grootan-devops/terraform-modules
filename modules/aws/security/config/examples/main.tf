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
  alias  = "frankfurt"
  region = "eu-central-1"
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
  tags           = { Team = "security" }
  bucket_name    = module.history.ready.name
  bucket_prefix  = "ireland"
  kms_key_arn    = module.kms.arn
  retention_days = 365

  changes_topic_arn        = "arn:aws:sns:eu-west-1:111122223333:every-change"
  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/read-custom-resources"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/platform-boundary"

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
    function-runtime = { managed_rule = "LAMBDA_FUNCTION_SETTINGS_CHECK", parameters = { runtime = "python3.14" }, before_deploy = true }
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

module "config_frankfurt" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"
  providers = { aws = aws.frankfurt }

  application   = "shop"
  environment   = "prod"
  name          = "main"
  bucket_name   = module.history.ready.name
  bucket_prefix = "frankfurt"
  encryption    = "aws_key"
  role          = { arn = "arn:aws:iam::111122223333:role/config-recorder" }
  recording     = { global_resources = false }
  resources     = { s3 = {} }
}

module "organization_config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"

  application     = "shop"
  environment     = "prod"
  name            = "all"
  create_recorder = false
  encryption      = "aws_key"

  organization_rules = {
    tags = { managed_rule = "REQUIRED_TAGS", parameters = { tag1Key = "Application" }, excluded_accounts = ["444455556666"] }
    queues = {
      resource_types = ["AWS::SQS::Queue"]
      debug_accounts = ["111122223333"]
      policy         = <<-GUARD
        rule dead_letters when resourceType == "AWS::SQS::Queue" {
          configuration.RedrivePolicy exists
        }
      GUARD
    }
  }

  organization_conformance_packs = { cis = { template_s3_uri = "s3://shop-config-packs/cis.yaml" } }
  conformance_packs              = { backup = { template_s3_uri = "s3://shop-config-packs/backup.yaml" } }
  allow_aggregation_by           = { audit = { account_id = "444455556666", region = "eu-west-1" } }
  azure_connectors               = { main = { client_id = "11111111-2222-3333-4444-555555555555", tenant_id = "66666666-7777-8888-9999-000000000000" } }
}
