terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "us-east-1"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  application = "orders"
  environment = "dev"
  name        = "ledger"

  # KP2: one logs statement per exported type, scoped to the exact log group the module creates.
  log_group_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/rds/cluster/${local.application}-${local.environment}-${local.name}"
  exported_log_types   = ["postgresql", "iam-db-auth-error"]
  logs_actions         = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
}

module "kms" {
  source = "../../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "data"

  service_principals = merge(
    {
      for type in local.exported_log_types : "rds${replace(type, "-", "")}" => {
        service            = "logs.${data.aws_region.current.region}.amazonaws.com"
        actions            = local.logs_actions
        encryption_context = { "aws:logs:arn" = "${local.log_group_arn_prefix}/${type}" }
      }
    },
    {
      flowlogs = {
        service            = "logs.${data.aws_region.current.region}.amazonaws.com"
        actions            = local.logs_actions
        encryption_context = { "aws:logs:arn" = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/vpc/${local.application}-${local.environment}-core/flow-logs" }
      }
      alarms = {
        service         = "cloudwatch.amazonaws.com"
        actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
        source_accounts = [data.aws_caller_identity.current.account_id]
      }
    },
  )
}

module "vpc" {
  source = "../../../../../../network/vpc"

  application = local.application
  environment = local.environment
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
  nat = { mode = "none" }
}

module "alerts" {
  source = "../../../../../../integration/sns"

  application = local.application
  environment = local.environment
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    ledgeralarms = "arn:${data.aws_partition.current.partition}:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:${local.application}-${local.environment}-${local.name}-*"
  }
}

# Caller-owned security group: clients reach PostgreSQL inside the VPC only.
resource "aws_security_group" "database" {
  name        = "${local.application}-${local.environment}-${local.name}-database"
  description = "Aurora PostgreSQL clients"
  vpc_id      = module.vpc.id
}

resource "aws_vpc_security_group_ingress_rule" "postgresql" {
  security_group_id = aws_security_group.database.id
  description       = "PostgreSQL from the VPC"
  ip_protocol       = "tcp"
  from_port         = 5432
  to_port           = 5432
  cidr_ipv4         = module.vpc.cidr_block
}

module "aurora" {
  source = "../../.."

  providers = {
    aws           = aws
    aws.secondary = aws
  }

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  network = {
    subnets            = { for index, id in module.vpc.subnet_ids["private"] : "private-${index}" => id }
    security_group_ids = [aws_security_group.database.id]
  }

  database = { engine_version = "16.4" }

  logging = { exports = local.exported_log_types }

  alarms = {
    create        = true
    sns_topic_arn = module.alerts.arn
  }
}

output "aurora" {
  description = "Aurora module outputs the composition checks at plan."
  value = {
    id                        = module.aurora.id
    name                      = module.aurora.name
    instance_ids              = module.aurora.instance_ids
    reader_autoscaling_target = module.aurora.reader_autoscaling_target
  }
}

output "log_group_arns_in_key_policy" {
  description = "Log group ARNs the key policy names in its logs encryption contexts."
  value       = [for type in local.exported_log_types : "${local.log_group_arn_prefix}/${type}"]
}
