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
  region = "eu-central-1"
}

module "handbook" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/knowledge-base?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "handbook"
  kms_key_arn = "arn:aws:kms:eu-central-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  data_sources = {
    documents = {
      s3   = { bucket_arn = "arn:aws:s3:::shop-dev-handbook" }
      sync = { every = "day" }
    }
  }
}
