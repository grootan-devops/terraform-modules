data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

# The free ways to S3 and S3 Express. Nothing in this network reaches the internet.
data "aws_ec2_managed_prefix_list" "storage" {
  for_each = toset(["s3", "s3express"])
  name     = "com.amazonaws.${data.aws_region.current.region}.${each.key}"
}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  topic_arn  = "arn:${local.partition}:sns:${local.region}:${local.account_id}:${var.application}-${var.environment}-alarms"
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
    work = { type = "isolated", cidr_blocks = { for index, zone in var.zones : zone => cidrsubnet(var.cidr_block, 4, index) } }
  }

  gateway_endpoints = { s3 = { enabled = true }, s3express = { enabled = true } }
  flow_logs         = { cloudwatch = { retention_in_days = var.log_retention_in_days } }
}

# The functions send messages to SQS without the internet.
module "endpoints" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-endpoint?ref=<version>"

  application    = var.application
  environment    = var.environment
  name           = "aws"
  vpc_id         = module.vpc.id
  subnet_ids     = slice(module.vpc.subnet_ids["work"], 0, var.endpoint_zones)
  security_group = { allowed_security_group_ids = { functions = module.functions_group.id } }
  endpoints      = { sqs = { service = "sqs" } }
}

module "functions_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "functions"
  vpc_id      = module.vpc.id

  egress = {
    files     = { security_group_id = module.files_group.id, from_port = 2049, to_port = 2049, description = "The file system" }
    messages  = { security_group_id = module.endpoints.security_group_id, from_port = 443, to_port = 443, description = "SQS" }
    s3        = { prefix_list_id = data.aws_ec2_managed_prefix_list.storage["s3"].id, from_port = 443, to_port = 443, description = "S3" }
    s3express = { prefix_list_id = data.aws_ec2_managed_prefix_list.storage["s3express"].id, from_port = 443, to_port = 443, description = "S3 Express" }
  }
}

module "files_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "files"
  vpc_id      = module.vpc.id
  ingress     = { functions = { security_group_id = module.functions_group.id, from_port = 2049, to_port = 2049, description = "The functions" } }
}

# No rule at all: the program that opens strange files can connect to nothing.
module "checker_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/security-group?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "checker"
  vpc_id      = module.vpc.id
}

# A security group does not filter DNS, and data can leave inside of DNS queries. So only names of AWS are answered.
module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = var.application
  environment = var.environment
  name        = "names"

  rule_groups = {
    names = {
      rules = {
        aws  = { priority = 100, action = "ALLOW", domains = ["*.${local.region}.${data.aws_partition.current.dns_suffix}", "*.${local.region}.on.aws"] }
        rest = { priority = 200, action = "BLOCK", domains = ["*"] }
      }
    }
  }
  associations = { main = { vpc_id = module.vpc.id, rule_group = "names", priority = 101 } }
  fail_mode    = { main = { vpc_id = module.vpc.id } }
  alerts       = { blocked = { sns_topic_arn = module.alarm_topic.arn, actions = ["BLOCK"] } }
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
