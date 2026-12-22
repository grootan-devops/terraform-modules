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

provider "aws" {
  alias  = "replica"
  region = "us-west-2"
}

# The primary key comes from security/kms in the primary Region (its arn output).
locals {
  primary_key_arn = "arn:aws:kms:us-east-1:111122223333:key/mrk-0123456789abcdef0123456789abcdef"
}

module "orders_replica_key" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms-multi-region?ref=<version>"

  providers = {
    aws.replica = aws.replica
  }

  application             = "shop"
  environment             = "prod"
  name                    = "orders"
  primary_key_arn         = local.primary_key_arn
  deletion_window_in_days = 30
  description             = "Replica of the orders primary key for disaster recovery in us-west-2."

  tags = {
    Team = "orders"
  }
}

output "replica_key_arn" {
  value = module.orders_replica_key.replica_key_arn
}

output "replica_alias_arn" {
  value = module.orders_replica_key.replica_alias_arn
}
