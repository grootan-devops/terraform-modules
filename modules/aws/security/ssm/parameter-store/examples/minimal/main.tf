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

module "api_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ssm/parameter-store?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "api"

  parameters = {
    log-level = { value = "info" }
  }
}
