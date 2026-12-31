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
  name                    = "data"
  deletion_window_in_days = var.protect_data ? 30 : 7

  service_principals = {
    database = {
      service     = "dsql.amazonaws.com"
      actions     = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:DescribeKey"]
      source_arns = ["arn:${local.partition}:dsql:${local.region}:${local.account_id}:cluster/*"]
    }
    # Lambda reads the releases of the admin page.
    releases = {
      service     = "lambda.amazonaws.com"
      actions     = ["kms:Decrypt"]
      source_arns = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:web-function/${local.base_name}-admin/revision/*"]
    }
  }
}

module "database" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dsql?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "main"
  kms_key_arn         = module.key.arn
  vpc_ids             = [var.vpc_id]
  deletion_protection = var.protect_data

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
  alerts = { changes = { sns_topic_arn = var.alarm_topic_arn } }
}

module "database_door" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database"
  vpc_id      = var.vpc_id
  subnet_ids  = slice(var.subnet_ids, 0, var.endpoint_zones)

  endpoints = {
    database = {
      service_name       = module.database.vpc_endpoint_service_name
      security_group_ids = { database = var.database_security_group_id }
      private_dns        = { enabled = true }
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "backups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/backup?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database"
  kms_key_arn = module.key.arn

  plans = {
    daily = {
      schedules = { daily = { at = var.backup.at, start_within_minutes = 60, keep_days = var.backup.keep_days } }
      resources = { arns = [module.database.arn] }
    }
  }

  force_delete = !var.protect_data
  alarms       = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "login" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/cognito?ref=<version>"

  application         = var.application
  environment         = var.environment
  name                = "login"
  deletion_protection = var.protect_data
  self_sign_up        = var.self_sign_up
  groups              = { staff = { description = "May use the admin page and see the data of all users." } }

  # The phone app and the website have their own form. The admin page uses the sign-in page of Cognito.
  domain = { prefix = "${local.base_name}-${local.account_id}" }
  clients = {
    phone   = {}
    website = {}
    admin = {
      callback_urls = ["https://${var.domain_name}/admin/callback"]
      logout_urls   = ["https://${var.domain_name}/admin/"]
    }
  }

  alarms = { create = var.alarms, sns_topic_arn = var.alarm_topic_arn }
}

module "releases" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/standard?ref=<version>"

  application   = var.application
  environment   = var.environment
  name          = "releases"
  kms_key_arn   = module.key.arn
  force_destroy = !var.protect_data

  policy_statements = {
    LambdaReadsReleases = {
      actions           = ["s3:GetObject", "s3:GetObjectVersion"]
      resource_suffixes = ["/*"]
      principals        = [{ type = "Service", identifiers = ["lambda.amazonaws.com"] }]
      conditions        = [{ test = "ArnLike", variable = "aws:SourceArn", values = ["arn:${local.partition}:lambda:${local.region}:${local.account_id}:web-function/${local.base_name}-admin/revision/*"] }]
    }
  }
}
