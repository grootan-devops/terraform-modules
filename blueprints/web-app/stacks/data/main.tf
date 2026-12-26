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

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/rds/*"]
      }]
    }
  }
}

module "database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/rds/aurora?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "main"
  kms_key_arn = module.key.arn

  engine             = "aurora-postgresql"
  engine_version     = var.database_engine_version
  database_name      = "app"
  subnet_ids         = var.database_subnet_ids
  security_group_ids = [var.database_security_group_id]
  master_user        = { name = "dbadmin", secret_arn = var.database_password_secret_arn }
  iam_users          = ["app"]
  data_api           = true

  instances  = { for number in range(var.database.copies) : "db${number + 1}" => {} }
  serverless = { min_capacity = var.database.min_capacity, max_capacity = var.database.max_capacity }
  insights   = var.database.insights

  backup_retention_days = var.database.backup_retention_days
  deletion_protection   = var.protect_data
  final_snapshot        = var.protect_data

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { problems = { sns_topic_arn = var.alarm_topic_arn } }
}

module "uploads" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "uploads"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data
  retention     = { delete_old_versions_after_days = var.old_file_versions_days }
}
