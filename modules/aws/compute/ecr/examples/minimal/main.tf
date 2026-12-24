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

module "ecr" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/ecr?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "images"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  repositories = {
    api    = {}
    worker = {}
  }
}
