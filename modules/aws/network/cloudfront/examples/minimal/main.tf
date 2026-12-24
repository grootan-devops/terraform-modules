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

module "site" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/cloudfront?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "site"
  origins = {
    files = { type = "s3", domain_name = "shop-dev-site.s3.eu-west-1.amazonaws.com" }
  }
}
