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

module "files" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/storage/s3/multi-region-access-point?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "files"

  buckets = {
    eu-west-1 = { name = "shop-dev-files-ireland" }
    us-east-1 = { name = "shop-dev-files-virginia" }
  }
}
