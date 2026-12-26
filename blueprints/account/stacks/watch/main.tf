data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  base_name  = "${var.application}-${var.environment}"
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "watch"
  deletion_window_in_days = 30

  service_principals = {
    trail = {
      service     = "cloudtrail.amazonaws.com"
      actions     = ["kms:GenerateDataKey", "kms:Decrypt", "kms:DescribeKey"]
      source_arns = ["arn:${local.partition}:cloudtrail:${local.region}:${local.account_id}:trail/${local.base_name}-account"]
    }
    config = {
      service         = "config.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [local.account_id]
    }
    events = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${local.base_name}-security" }
    }
  }
}

module "security_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "security"
  kms_key_arn = module.key.arn

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  subscriptions = { mail = { protocol = "email", endpoint = var.security_email } }
}

module "history" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application  = var.application
  environment  = var.environment
  name         = "security-history"
  kms_key_arn  = module.key.arn
  log_delivery = ["cloudtrail", "config"]
  retention    = { delete_after_days = var.history_days }
}

module "trail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cloudtrail?ref=<version>"
  count  = var.main_region && contains(var.watch, "cloudtrail") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  bucket_name = module.history.ready.name
  kms_key_arn = module.key.arn
  alerts      = { security = { sns_topic_arn = module.security_topic.arn } }

  alert_regions = var.alert_regions
}

module "config" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/config?ref=<version>"
  count  = contains(var.watch, "config") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  bucket_name = module.history.ready.name
  kms_key_arn = module.key.arn
  recording   = { every = var.record_changes_every, global_resources = var.main_region }
  resources   = { for service in var.checked_services : service => {} }
  alerts      = { security = { sns_topic_arn = module.security_topic.arn } }
}

module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"
  count  = contains(var.watch, "guardduty") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  alerts      = { security = { sns_topic_arn = module.security_topic.arn } }
}

module "inspector" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"
  count  = contains(var.watch, "inspector") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
}

module "detective" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/detective?ref=<version>"
  count  = contains(var.watch, "detective") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
}

module "macie" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/macie?ref=<version>"
  count  = contains(var.watch, "macie") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  jobs = {
    personal-data = {
      description    = "Personal data where we expect it, and where we do not."
      bucket_tags    = { PersonalData = "yes" }
      every          = "week"
      sample_percent = 10
    }
  }

  alerts = { security = { sns_topic_arn = module.security_topic.arn } }
}

module "security_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/security-hub?ref=<version>"
  count  = contains(var.watch, "security-hub") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  encryption  = "aws_key"
}
