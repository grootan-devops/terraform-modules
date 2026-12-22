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
  application = "dns"
  environment = "dev"
  name        = "hub"

  # S1: the key policy names the exact query log group the resolver module creates.
  query_log_group_arn = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/route53resolver/${local.application}-${local.environment}-${local.name}/query-logs"
}

module "kms" {
  source = "../../../../../../security/kms"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = "network"

  service_principals = {
    querylogs = {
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
      encryption_context = { "aws:logs:arn" = local.query_log_group_arn }
    }
    alarms = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey"]
      source_accounts = [data.aws_caller_identity.current.account_id]
    }
  }
}

module "vpc" {
  source = "../../../../../vpc"

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"
  ha          = { az_count = 2 }
  nat         = { mode = "none" }
  logging     = { create = false }

  subnets = {
    private = { cidrs = ["10.0.16.0/20", "10.0.32.0/20"] }
  }
}

module "alarm_topic" {
  source = "../../../../../../integration/sns"

  application = local.application
  environment = local.environment
  name        = "alarms"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:${data.aws_partition.current.partition}:cloudwatch:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:alarm:*"
  }
}

module "resolver" {
  source = "../../.."

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  network = {
    vpc_id     = module.vpc.id
    subnet_ids = module.vpc.subnet_ids["private"]
  }

  inbound  = { create = true, allowed_cidr_blocks = ["192.168.0.0/16"] }
  outbound = { create = true }

  # Associated with no VPC here: the hub shares it with spokes through security/ram (rule_arns).
  rules = {
    onprem = {
      domain_name = "corp.example.com"
      target_ips  = [{ ip = "192.168.10.10" }, { ip = "192.168.20.10" }]
    }
  }

  # Built from the topic's name output, which is known at plan, so the module's alarm check can run in
  # this plan-only test. A stack may pass module.alarm_topic.arn instead.
  alarms = {
    create        = true
    sns_topic_arn = "arn:${data.aws_partition.current.partition}:sns:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:${module.alarm_topic.name}"
  }
}

output "query_log_group_arn_in_key_policy" {
  description = "Log group ARN the key policy names in its encryption context (S1)."
  value       = local.query_log_group_arn
}

output "vpc" {
  description = "VPC outputs the composition checks."
  value = {
    availability_zone_names = module.vpc.availability_zone_names
    private_subnet_ids      = module.vpc.subnet_ids["private"]
  }
}

output "resolver" {
  description = "Resolver outputs the composition checks."
  value = {
    name                 = module.resolver.name
    log_group_name       = module.resolver.log_group_name
    rule_arns            = module.resolver.rule_arns
    rule_association_ids = module.resolver.rule_association_ids
    endpoint_ids         = module.resolver.endpoint_ids
    security_group_ids   = module.resolver.security_group_ids
  }
}
