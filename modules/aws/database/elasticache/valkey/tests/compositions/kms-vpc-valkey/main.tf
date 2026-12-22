terraform {
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  log_group_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/vendedlogs/elasticache/orders-dev-cache"
  logs_key_actions     = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
}

# One key serves the cache, its snapshots and its log groups (README, caller key policy statements KP2 and KP3).
module "kms" {
  source = "../../../../../../security/kms"

  # No replica key here; the alias still needs a provider.
  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "cache"

  service_principals = {
    elasticache = {
      service         = "elasticache.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey", "kms:CreateGrant"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
    logsslow = {
      service            = "logs.${data.aws_region.current.region}.amazonaws.com"
      actions            = local.logs_key_actions
      encryption_context = { "aws:logs:arn" = "${local.log_group_arn_prefix}/slow-log" }
    }
    logsengine = {
      service            = "logs.${data.aws_region.current.region}.amazonaws.com"
      actions            = local.logs_key_actions
      encryption_context = { "aws:logs:arn" = "${local.log_group_arn_prefix}/engine-log" }
    }
  }
}

module "vpc" {
  source = "../../../../../../network/vpc"

  application = "orders"
  environment = "dev"
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.0.0/20", "10.0.16.0/20", "10.0.32.0/20"] }
  }
}

# A client group whose ID is unknown at plan, as it would be from a compute module.
resource "aws_security_group" "client" {
  name        = "orders-dev-cache-client"
  description = "Cache clients"
  vpc_id      = module.vpc.id
}

module "valkey" {
  source = "../../.."

  application = "orders"
  environment = "dev"
  name        = "cache"
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { client = aws_security_group.client.id }
  }

  access = {
    users = {
      app = { access_string = "on ~orders:* +@all -@dangerous" }
    }
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:ops-alerts"
  }
}

output "endpoint" {
  value = module.valkey.endpoint
}

output "connect_policy_json" {
  value = module.valkey.connect_policy_json
}
