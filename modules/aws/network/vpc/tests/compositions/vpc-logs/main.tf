terraform {
  required_version = ">= 1.9.0"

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
  name        = "core"

  # KP1: the key policy names the exact flow log group the VPC module creates.
  flow_log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/vpc/${local.application}-${local.environment}-${local.name}/flow-logs"
}

module "kms" {
  source = "../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "network"

  service_principals = {
    flowlogs = {
      service = "logs.${data.aws_region.current.region}.amazonaws.com"
      actions = [
        "kms:Encrypt",
        "kms:Decrypt",
        "kms:ReEncryptFrom",
        "kms:ReEncryptTo",
        "kms:GenerateDataKey",
        "kms:GenerateDataKeyWithoutPlaintext",
        "kms:DescribeKey",
      ]
      encryption_context = { "aws:logs:arn" = local.flow_log_group_arn }
    }
  }
}

module "vpc" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    public  = { cidrs = ["10.0.0.0/24", "10.0.1.0/24", "10.0.2.0/24"] }
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20", "10.0.48.0/20"] }
  }
}

output "kms_key_arn" {
  description = "Key created by security/kms."
  value       = module.kms.arn
}

output "flow_log_group_arn_in_key_policy" {
  description = "Log group ARN the key policy names in its encryption context."
  value       = local.flow_log_group_arn
}

output "vpc" {
  description = "VPC module outputs the composition checks."
  value = {
    name                    = module.vpc.name
    kms_key_arn             = module.vpc.kms_key_arn
    flow_log_group_arn      = module.vpc.flow_log_group_arn
    role_arn                = module.vpc.role_arn
    availability_zone_names = module.vpc.availability_zone_names
    private_subnet_ids      = module.vpc.subnet_ids["private"]
  }
}
