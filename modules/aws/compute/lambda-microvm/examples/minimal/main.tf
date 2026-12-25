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

module "runner" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/compute/lambda-microvm?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "runner"
  code        = { bucket = "shop-dev-releases", key = "runner/1.0.0.zip" }
}
