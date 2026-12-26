data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_arn  = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms"

  tiers = { public = 0, app = 4, database = 8 }
  cidr_blocks = {
    for tier, first in local.tiers : tier => { for index, zone in var.zones : zone => cidrsubnet(var.cidr_block, 4, first + index) }
  }
}

module "key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application             = var.application
  environment             = var.environment
  name                    = "network"
  deletion_window_in_days = var.protect ? 30 : 7

  service_principals = {
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = [local.account_id]
    }
    alerts = {
      service            = "events.amazonaws.com"
      actions            = ["kms:GenerateDataKey", "kms:Decrypt"]
      encryption_context = { "aws:sns:topicArn" = local.topic_arn }
    }
  }

  key_policy_statements = {
    logs = {
      principals = { Service = ["logs.${local.region}.${data.aws_partition.current.dns_suffix}"] }
      actions    = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
      conditions = [{
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vpc/${var.application}-${var.environment}-*"]
      }]
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "main"
  cidr_block  = var.cidr_block
  kms_key_arn = module.key.arn

  subnets = {
    public   = { type = "public", cidr_blocks = local.cidr_blocks["public"] }
    app      = { type = "private", cidr_blocks = local.cidr_blocks["app"] }
    database = { type = "isolated", cidr_blocks = local.cidr_blocks["database"] }
  }

  nat = {
    mode = var.nat_mode
    zone = var.nat_mode == "single_zone" ? var.zones[0] : null
  }

  gateway_endpoints = { s3 = { enabled = true } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
  alarms            = { create = var.alarms, sns_topic_arn = module.alarm_topic.arn }
}

#trivy:ignore:AWS-0104 #trivy:ignore:AWS-0107
module "load_balancer_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "load-balancer"
  vpc_id      = module.vpc.id

  ingress = {
    https = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Users" }
    http  = { cidr_ipv4 = "0.0.0.0/0", from_port = 80, to_port = 80, description = "Users, only for the redirect to HTTPS" }
  }
  egress = { app = { security_group_id = module.app_group.id, from_port = var.app_port, to_port = var.app_port } }
}

#trivy:ignore:AWS-0104
module "app_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "app"
  vpc_id      = module.vpc.id

  ingress = { load_balancer = { security_group_id = module.load_balancer_group.id, from_port = var.app_port, to_port = var.app_port } }
  egress = {
    https    = { cidr_ipv4 = "0.0.0.0/0", from_port = 443, to_port = 443, description = "Images, logs and AWS APIs" }
    database = { security_group_id = module.database_group.id, from_port = 5432, to_port = 5432 }
  }
}

module "database_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "database"
  vpc_id      = module.vpc.id
  ingress     = { app = { security_group_id = module.app_group.id, from_port = 5432, to_port = 5432 } }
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
