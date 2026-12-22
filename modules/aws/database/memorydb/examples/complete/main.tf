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

# security/kms declares an aws.replica alias; this example creates no replica key.
provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
}

# One key for the cluster and its snapshots. MemoryDB documents no service principal statement; the
# role that runs Terraform is a key user (README statement KP1). AWS creates one grant per cluster.
module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  providers = {
    aws         = aws
    aws.replica = aws.replica
  }

  application = "orders"
  environment = "prod"
  name        = "memorydb"

  key_user_arns = {
    terraform = "arn:${local.partition}:iam::${local.account_id}:role/terraform"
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

# Encrypted topic for alarm notifications. It is not used for notification_topic_arn: MemoryDB must not
# publish cluster events to an encrypted topic (route events through EventBridge instead).
module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "memorydb-alerts"
  kms_key_arn = module.kms.arn
}

module "memorydb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "store"
  tags        = { cost-centre = "orders" }
  kms_key_arn = module.kms.arn

  network = {
    vpc_id                     = module.vpc.id
    subnet_ids                 = module.vpc.subnet_ids["private"]
    ingress_security_group_ids = { api = "sg-0123456789abcdef0", worker = "sg-0fedcba9876543210" }
  }

  cluster    = { node_type = "db.r7g.large", engine_version = "7.3" }
  topology   = { shards = 2, replicas_per_shard = 2 }
  ha         = { multi_az = true }
  parameters = { "maxmemory-policy" = "volatile-lru" }

  access = {
    users = {
      api    = { access_string = "on ~orders:* -@all +@read +@write -@dangerous" }
      worker = { access_string = "on ~orders:* -@all +@read" }
    }
    # A password user created in another stack, which keeps its own secret and state.
    existing_user_names = ["orders-prod-legacy"]
  }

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
    sns_topic_arn = module.alerts.arn
    thresholds    = { evictions = 1, curr_connections = 5000, database_memory_usage = 75 }
  }
}

output "endpoint" {
  value = module.memorydb.endpoint
}

output "connect_policy_json" {
  value = module.memorydb.connect_policy_json
}

output "alarm_arns" {
  value = module.memorydb.alarm_arns
}
