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
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/*"]
      }]
    }
    log-delivery = {
      principals = { Service = ["delivery.logs.amazonaws.com"] }
      actions    = ["kms:GenerateDataKey", "kms:Decrypt"]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:*"] }]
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

module "documents" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "documents"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_old_versions_after_days = 30 }
}

module "knowledge" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "documents"
  description = "Documents that the agent may read."
  kms_key_arn = module.key.arn

  data_sources = {
    documents = {
      s3   = { bucket_arn = module.documents.arn, kms_key_arn = module.key.arn }
      sync = { every = var.read_documents_every, day = var.read_documents_every == "week" ? "monday" : null }
    }
  }

  logs    = { create = true, retention_in_days = var.log_retention_in_days }
  tracing = var.tracing
  alarms  = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}
