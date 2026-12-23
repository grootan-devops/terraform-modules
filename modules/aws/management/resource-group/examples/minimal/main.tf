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

module "groups" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resource-group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"

  groups = {
    all = { match_tags = { Application = ["orders"], Environment = ["prod"] } }
  }
}
