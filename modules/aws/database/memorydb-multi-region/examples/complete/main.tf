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
  alias  = "primary"
  region = "us-east-1"
}

provider "aws" {
  alias  = "replica"
  region = "eu-west-1"
}

# Production shape: 4 shards, coordinated updates, explicit suffix, caller tags. Member clusters in
# each Region join with database/memorydb multi_region.cluster_name = module output.
module "memorydb_multi_region" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb-multi-region?ref=<version>"

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  application                      = "orders"
  environment                      = "prod"
  name                             = "store"
  multi_region_cluster_name_suffix = "orders-store"
  kms_key_arn                      = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  replica_kms_key_arn              = "arn:aws:kms:eu-west-1:111122223333:key/2f6d5e9a-0b3c-4d4e-9f5a-7b8c9d0e1f2a"

  cluster = {
    node_type       = "db.r7g.2xlarge"
    engine_version  = "7.3"
    num_shards      = 4
    description     = "Orders store, active in us-east-1 and eu-west-1"
    update_strategy = "coordinated"
  }

  tags = {
    Owner = "platform"
  }
}

output "multi_region_cluster_name" {
  value = module.memorydb_multi_region.multi_region_cluster_name
}

output "arn" {
  value = module.memorydb_multi_region.arn
}
