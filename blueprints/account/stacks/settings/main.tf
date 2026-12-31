data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region

  # Lake Formation then says who sees which table, column by column.
  guarded_lake = var.data_lake && length(var.lake_admin_arns) > 0
}

module "iam" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/iam?ref=<version>"
  count  = var.main_region ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  account_alias = { enabled = true, name = var.account_alias }
}

module "s3" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/s3?ref=<version>"
  count  = var.main_region || var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  encryption          = "aws_key"
  block_public_access = var.main_region ? {} : null
  s3_tables_catalog = {
    create         = var.data_lake
    lake_formation = { create = local.guarded_lake, kms_key_arns = local.guarded_lake ? var.lake_key_arns : {} }
  }
}

module "ec2" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ec2?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
  encryption  = "aws_key"
}

module "ssm" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ssm?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecr?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "api_logs" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/api-gateway?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
}

module "backup" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "account"
  services    = var.backup_services
}

module "catalog_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  count  = var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "data-catalog"
}

module "data_catalog" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/data-catalog?ref=<version>"
  count  = var.data_lake ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  kms_key_arn = module.catalog_key[0].arn

  lake_formation = local.guarded_lake ? { admins = var.lake_admin_arns, full_table_access_engines = true } : null
}

module "inventory" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-explorer?ref=<version>"
  count  = contains(var.uses, "inventory") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "inventory"
  index_type  = var.main_region ? "AGGREGATOR" : "LOCAL"
  views       = { all = { default = true } }
}

module "zone_shifts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"
  count  = contains(var.uses, "zone-shifts") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
}

module "mail" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ses?ref=<version>"
  count  = contains(var.uses, "mail") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "mail"
}

module "containers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/ecs?ref=<version>"
  count  = contains(var.uses, "containers") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"

  # A week to see an update of Fargate coming, and an app that runs on when its logs cannot be sent.
  fargate_update_wait_days = 7
  default_log_mode         = "non-blocking"
}

module "text_messages" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/sns?ref=<version>"
  count  = contains(var.uses, "text-messages") ? 1 : 0

  application         = var.application
  environment         = var.environment
  name                = "sms"
  monthly_spend_limit = var.sms_monthly_limit
  default_sms_type    = "Transactional"
}

module "traces" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/cloudwatch?ref=<version>"
  count  = contains(var.uses, "traces") ? 1 : 0

  application        = var.application
  environment        = var.environment
  name               = "account"
  transaction_search = { enabled = true, indexed_percent = 1 }
}

module "ai_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"
  count  = contains(var.uses, "ai") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "ai"

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/bedrock/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "ai" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"
  count  = contains(var.uses, "ai") ? 1 : 0

  application = var.application
  environment = var.environment
  name        = "account"
  kms_key_arn = module.ai_key[0].arn

  # Who called which model, with question and answer. They can hold personal data, so they stay only a few days.
  invocation_logs = { create = true, types = ["text"], retention_in_days = 7 }
}
