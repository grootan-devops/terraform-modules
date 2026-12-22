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

# security/kms declares an aws.replica alias; this example creates no replica key.
provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region
  partition  = data.aws_partition.current.partition

  # The cache module names its log groups /aws/vendedlogs/elasticache/<application>-<environment>-<name>/<type>.
  log_group_arn_prefix = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/vendedlogs/elasticache/orders-prod-session"
  logs_key_actions     = ["kms:Encrypt", "kms:Decrypt", "kms:ReEncryptFrom", "kms:ReEncryptTo", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey"]
}

# One key for the cache, its snapshots and its log groups. Statements KP2 and KP3 from the module README.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "orders"
  environment = "prod"
  name        = "session-cache"

  service_principals = {
    elasticache = {
      service         = "elasticache.amazonaws.com"
      actions         = ["kms:Decrypt", "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext", "kms:DescribeKey", "kms:CreateGrant"]
      source_accounts = [local.account_id]
    }
    logsslow = {
      service            = "logs.${local.region}.amazonaws.com"
      actions            = local.logs_key_actions
      encryption_context = { "aws:logs:arn" = "${local.log_group_arn_prefix}/slow-log" }
    }
    logsengine = {
      service            = "logs.${local.region}.amazonaws.com"
      actions            = local.logs_key_actions
      encryption_context = { "aws:logs:arn" = "${local.log_group_arn_prefix}/engine-log" }
    }
  }
}

module "vpc" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.10.0.0/16"

  subnets = {
    public  = { cidrs = ["10.10.0.0/24", "10.10.1.0/24", "10.10.2.0/24"] }
    private = { cidrs = ["10.10.16.0/20", "10.10.32.0/20", "10.10.48.0/20"] }
  }
}

# The password of the legacy user lives in a secret managed elsewhere; it is read ephemerally and never
# reaches plan or state.
ephemeral "aws_secretsmanager_secret_version" "legacy_password" {
  secret_id = "orders/prod/session-cache/legacy"
}

module "cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/elasticache/valkey?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "session"
  tags        = { cost-centre = "orders" }
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { api = "sg-0123456789abcdef0", worker = "sg-0fedcba9876543210" }
  }

  engine_version = "9.2"
  node_type      = "cache.r7g.large"
  topology       = { cluster_mode = "enabled", shards = 3, replicas_per_shard = 2 }
  ha             = { multi_az = true }
  durability     = "async"
  parameters     = { "maxmemory-policy" = "volatile-lru", "reserved-memory-percent" = "25" }

  access = {
    users = {
      api    = { access_string = "on ~session:* -@all +@read +@write -@dangerous" }
      worker = { access_string = "on ~session:* -@all +@read" }
      legacy = { authentication = "password", password_version = 1, access_string = "on ~legacy:* -@all +@read" }
    }
  }
  user_passwords = { legacy = ephemeral.aws_secretsmanager_secret_version.legacy_password.secret_string }

  logging = { slow_log = true, engine_log = true, log_format = "json", retention_in_days = 90 }

  backup = {
    retention_days = 14
    window         = "02:00-03:00"
    final_snapshot = true
  }

  maintenance = {
    window                     = "sun:04:00-sun:05:00"
    auto_minor_version_upgrade = true
  }

  alarms = {
    create        = true
    sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"
    thresholds    = { evictions = 1, curr_connections = 5000, database_memory_usage = 75 }
  }
}

output "endpoint" {
  value = module.cache.endpoint
}

output "connect_policy_json" {
  value = module.cache.connect_policy_json
}

output "alarm_arns" {
  value = module.cache.alarm_arns
}
