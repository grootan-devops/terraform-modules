data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "data"
  deletion_window_in_days = var.protect_data ? 30 : 7

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms" }
    }
    new_files = {
      service         = "s3.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
  }
}

module "alarm_topic" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "alarms"
  kms_key_arn = module.key.arn
  publishers  = { alarms = "arn:${local.partition}:cloudwatch:${local.region}:${local.account_id}:alarm:*" }

  policy_statements = {
    EventBridge = {
      actions            = ["SNS:Publish"]
      service_principals = ["events.amazonaws.com"]
      conditions         = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]
    }
  }

  subscriptions = var.alarm_email == null ? {} : { mail = { protocol = "email", endpoint = var.alarm_email } }
}

module "jobs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "jobs"
  kms_key_arn = module.key.arn
  producers   = { incoming_files = module.incoming.arn }

  visibility_timeout_seconds = 6 * var.longest_job_seconds

  alarms = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}

module "incoming" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "incoming"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_after_days = var.incoming_files_days }
  notifications = { queues = { jobs = { arn = module.jobs.ready_arn } } }
}

module "results" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "results"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }
}
