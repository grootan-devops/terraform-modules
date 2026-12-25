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

module "search" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/domain?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "search"
  kms_key_arn        = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  admin_role_arn     = "arn:aws:iam::111122223333:role/search-admin"
  security_group_ids = ["sg-0123456789abcdef0"]

  subnets = {
    eu-west-1a = "subnet-0123456789abcdef0"
    eu-west-1b = "subnet-0123456789abcdef1"
    eu-west-1c = "subnet-0123456789abcdef2"
  }
}
