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

module "node_group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/node_group?ref=<version>"

  application  = "shop"
  environment  = "dev"
  name         = "workers"
  cluster_name = "shop-dev-core"
  kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"

  network = {
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
  }
}

output "node_group_name" {
  value = module.node_group.name
}
