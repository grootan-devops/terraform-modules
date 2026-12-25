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
  region = "eu-west-1"
}

module "cluster" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/eks?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "main"
  kubernetes_version = "1.36"
  subnet_ids         = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  access = {
    admins = {
      principal_arn = "arn:aws:iam::111122223333:role/platform-admin"
      permissions   = { cluster_admin = [] }
    }
  }

  node_groups = { main = { instance_types = ["m7g.large"] } }
}
