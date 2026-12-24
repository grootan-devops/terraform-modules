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

module "events" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/appsync/events?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "live"

  channels = {
    orders = {}
  }
}
