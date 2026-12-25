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

module "products" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/opensearch/serverless?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "products"
  type        = "search"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  network     = { vpc_endpoint_ids = ["vpce-0123456789abcdef0"] }
  writer_arns = { shop = "arn:aws:iam::111122223333:role/shop" }
}
