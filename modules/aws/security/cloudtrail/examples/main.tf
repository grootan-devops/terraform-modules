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
  alias  = "management"
  region = "eu-west-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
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

module "new_files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "trail-new-files"
  kms_key_arn = module.kms.arn
  publishers  = { trail = "arn:aws:cloudtrail:eu-west-1:111122223333:trail/shop-prod-main" }
}

module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"

  application           = "shop"
  environment           = "prod"
  name                  = "main"
  tags                  = { Team = "security" }
  bucket_name           = module.files.ready.name
  bucket_prefix         = "trail"
  encryption            = "customer_key"
  kms_key_arn           = module.kms.arn
  enabled               = true
  all_regions           = true
  management_events     = { exclude = ["rds_data"] }
  insights              = ["error_rate"]
  files_topic_arn       = module.new_files.ready_arn
  record_own_deliveries = false

  managed_policy_arns      = ["arn:aws:iam::111122223333:policy/shop-prod-trail"]
  permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

  data_events = {
    customer-files = { type = "AWS::S3::Object", arns = ["arn:aws:s3:::shop-prod-customer-files/"], except_arn_endings = [".tmp"] }
    order-changes  = { type = "AWS::DynamoDB::Table", arns = ["arn:aws:dynamodb:eu-west-1:111122223333:table/orders"], only = "write" }
  }

  network_events = {
    s3 = { service = "s3.amazonaws.com" }
  }

  logs   = { create = true, retention_in_days = 3 }
  alerts = { security = { sns_topic_arn = module.alerts.arn, events = ["trail_changed", "root_used", "login_without_mfa", "key_deletion"] } }

  alert_regions = ["us-east-1", "us-east-2", "us-west-2", "eu-north-1", "ap-southeast-2"]
}

module "organization_trail" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"
  providers = { aws = aws.management }

  application                = "company"
  environment                = "prod"
  name                       = "organization"
  organization               = true
  delegated_admin_account_id = "222233334444"
  bucket_name                = "company-prod-organization-trail"
  encryption                 = "aws_key"
  logs                       = { create = true, retention_in_days = 3 }
  role                       = { arn = "arn:aws:iam::444455556666:role/organization-trail" }
}
