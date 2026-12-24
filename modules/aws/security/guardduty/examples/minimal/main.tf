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

module "guardduty" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/guardduty?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "main"
}
