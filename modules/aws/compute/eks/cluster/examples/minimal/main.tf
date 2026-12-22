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

module "eks_cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks/cluster?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "core"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0d6c5bd2-6a6f-4c2d-9e1a-5b3f7c8d9e0f"

  kubernetes = {
    version = "1.33"
  }

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaaa", "subnet-0bbbbbbbbbbbbbbbb"]
  }

  access = {
    entries = {
      platform_admin = {
        principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
        policies = {
          cluster_admin = { policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy" }
        }
      }
    }
  }
}

output "cluster_name" {
  value = module.eks_cluster.name
}

output "endpoint" {
  value = module.eks_cluster.endpoint
}
