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
  region = "us-east-1"
}

module "api_gateway_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/api-gateway?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "main"
}
