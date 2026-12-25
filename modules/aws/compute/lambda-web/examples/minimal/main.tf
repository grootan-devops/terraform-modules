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

module "shop" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-web?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "web"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  revisions = { app = { code = { bucket = "shop-dev-releases", key = "web/1.0.0.zip" } } }
}
