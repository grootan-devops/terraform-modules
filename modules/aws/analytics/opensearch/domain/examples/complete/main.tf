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
  region = "eu-west-1"
}

provider "aws" {
  alias  = "replica"
  region = "eu-central-1"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  application = "shop"
  environment = "prod"
  name        = "search"

  # The module names the domain <application>-<environment>-<name> (28 characters at most) and its
  # log groups /aws/opensearch/domains/<domain>/<type>; the key policy needs those names up front.
  domain_name    = "shop-prod-search"
  deployer_role  = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/terraform-deployer"
  log_group_base = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/opensearch/domains/${local.domain_name}"
  log_suffixes = {
    application = "application-logs"
    audit       = "audit-logs"
    searchslow  = "search-slow-logs"
    indexslow   = "index-slow-logs"
  }
}

# Caller-owned key with the statements the domain needs (module README, caller key policy K1 and K3).
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = local.application
  environment = local.environment
  name        = local.name

  # K1: the deployer creates the domain's grant. grant_user_arns grants kms:CreateGrant, kms:ListGrants
  # and kms:RevokeGrant, all with kms:GrantIsForAWSResource = true.
  grant_user_arns = { deployer = local.deployer_role }

  # K2 is not in the key policy: give the deployer kms:DescribeKey on this key in its own IAM policy
  # (the root statement lets IAM grant it). key_user_arns would also grant encrypt and decrypt actions.

  # K3: CloudWatch Logs encrypts each log group, scoped by the log group ARN in the encryption context.
  service_principals = {
    for label, suffix in local.log_suffixes : "logs${label}" => {
      service = "logs.${data.aws_region.current.region}.amazonaws.com"
      actions = [
        "kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo",
        "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey",
      ]
      encryption_context = {
        "aws:logs:arn" = "${local.log_group_base}/${suffix}"
      }
    }
  }
}

# Production: Multi-AZ with standby across three zones, three dedicated masters, three data nodes,
# UltraWarm and cold storage, every log type, alarms to SNS and a custom endpoint.
module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application = local.application
  environment = local.environment
  name        = local.name
  kms_key_arn = module.kms.arn

  tags = {
    DataClassification = "internal"
  }

  engine = {
    version = "OpenSearch_3.9"
    advanced_options = {
      "rest.action.multi.allow_explicit_index" = "true"
    }
  }

  ha = {
    availability_zone_count = 3
    standby                 = true
  }

  cluster = {
    instance_type  = "r7g.large.search"
    instance_count = 3
    dedicated_master = {
      enabled = true
      type    = "m7g.large.search"
      count   = 3
    }
    warm = {
      count                = 3
      type                 = "ultrawarm1.medium.search"
      cold_storage_enabled = true
    }
  }

  storage = {
    volume_type = "gp3"
    volume_size = 500
    iops        = 6000
    throughput  = 250
  }

  network = {
    vpc_id                     = "vpc-0a1b2c3d4e5f60718"
    subnet_ids                 = ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"]
    ingress_security_group_ids = ["sg-0123456789abcdef0"]
  }

  access = {
    principal_arns = [
      "arn:aws:iam::111122223333:role/search-writer",
      "arn:aws:iam::111122223333:role/search-reader",
    ]
  }

  fine_grained_access = {
    master_user_arn = "arn:aws:iam::111122223333:role/search-admin"
  }

  endpoint = {
    tls_security_policy = "Policy-Min-TLS-1-2-PFS-2023-10"
    custom = {
      domain_name     = "search.example.com"
      certificate_arn = "arn:aws:acm:eu-west-1:111122223333:certificate/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
    }
  }

  maintenance = {
    off_peak_start      = "02:00"
    deployment_strategy = "CapacityOptimized"
  }

  logging = {
    log_types         = ["ES_APPLICATION_LOGS", "AUDIT_LOGS", "SEARCH_SLOW_LOGS", "INDEX_SLOW_LOGS"]
    retention_in_days = 365
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:eu-west-1:111122223333:search-alerts"
    thresholds = {
      free_storage_space = 51200
    }
  }
}

output "endpoint" {
  value = module.search.endpoint
}

output "client_policy_json" {
  value = module.search.client_policy_json
}

output "alarm_arns" {
  value = module.search.alarm_arns
}
