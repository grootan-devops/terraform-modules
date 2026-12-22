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
  region = "us-west-2"
}

# Two-Region Valkey 7.3 multi-Region cluster with one shard, using existing keys in each Region.
module "memorydb_multi_region" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/memorydb-multi-region?ref=<version>"

  providers = {
    aws.primary = aws.primary
    aws.replica = aws.replica
  }

  application         = "orders"
  environment         = "dev"
  name                = "store"
  kms_key_arn         = "arn:aws:kms:us-east-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  replica_kms_key_arn = "arn:aws:kms:us-west-2:111122223333:key/1e5c4d8f-9a2b-4c3d-8e4f-6a7b8c9d0e1f"

  cluster = {
    node_type = "db.r7g.xlarge"
  }
}

output "multi_region_cluster_name" {
  value = module.memorydb_multi_region.multi_region_cluster_name
}
