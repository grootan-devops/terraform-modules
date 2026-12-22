terraform {
  required_version = ">= 1.17.0"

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

# Two-node Valkey 7.3 MemoryDB cluster (one shard, primary plus replica, Multi-AZ), encrypted with an
# existing key, TLS on, one read-only IAM user, 7-day snapshots, alarms off.
module "memorydb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "store"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  network = {
    vpc_id                     = "vpc-0123456789abcdef0"
    subnet_ids                 = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
    ingress_security_group_ids = { api = "sg-0123456789abcdef0" }
  }

  access = {
    users = { api = {} }
  }
}

output "endpoint" {
  value = module.memorydb.endpoint
}

output "connect_policy_json" {
  value = module.memorydb.connect_policy_json
}
