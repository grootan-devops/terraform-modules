terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

# One key for the cluster and its snapshots. MemoryDB documents no service principal statement (README,
# KP2 not added); the applying role is a key user (KP1).
module "kms" {
  source = "../../../../../security/kms"

  # No replica key here; the alias still needs a provider.
  providers = {
    aws         = aws
    aws.replica = aws
  }

  application = "orders"
  environment = "dev"
  name        = "memorydb"

  key_user_arns = {
    terraform = "arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:role/terraform"
  }
}

module "vpc" {
  source = "../../../../../network/vpc"

  application = "orders"
  environment = "dev"
  name        = "core"
  kms_key_arn = module.kms.arn
  cidr_block  = "10.0.0.0/16"

  subnets = {
    private = { cidrs = ["10.0.0.0/20", "10.0.16.0/20", "10.0.32.0/20"] }
  }
}

# Alarm notifications only. notification_topic_arn stays null: integration/sns topics are always
# encrypted, and MemoryDB must not publish events to an encrypted topic.
module "alerts" {
  source = "../../../../../integration/sns"

  application = "orders"
  environment = "dev"
  name        = "alerts"
  kms_key_arn = module.kms.arn
}

# A client group whose ID is unknown at plan, as it would be from a compute module.
resource "aws_security_group" "client" {
  name        = "orders-dev-memorydb-client"
  description = "MemoryDB clients"
  vpc_id      = module.vpc.id
}

module "memorydb" {
  source = "../../.."

  application = "orders"
  environment = "dev"
  name        = "store"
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
    sns_topic_arn = module.alerts.arn
  }
}

output "endpoint" {
  value = module.memorydb.endpoint
}

output "connect_policy_json" {
  value = module.memorydb.connect_policy_json
}
