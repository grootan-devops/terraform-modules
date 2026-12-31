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
    for service in ["cloudwatch", "events"] : service => {
      service            = "${service}.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms" }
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

module "table" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dynamodb?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "main"
  kms_key_arn = module.key.arn

  partition_key  = { name = "pk" }
  sort_key       = { name = "sk" }
  global_indexes = { by_type = { partition_keys = [{ name = "type" }], sort_keys = [{ name = "sk" }] } }
  capacity       = { max_read_units = var.table.max_read_units, max_write_units = var.table.max_write_units }

  deletion_protection    = var.protect_data
  point_in_time_recovery = { days = var.table.recovery_days }

  alarms = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
  alerts = { problems = { sns_topic_arn = module.alarm_topic.arn } }
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "login"
  deletion_protection = var.protect_data
  self_sign_up        = var.self_sign_up
  clients             = { app = {} }
  alarms              = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}
