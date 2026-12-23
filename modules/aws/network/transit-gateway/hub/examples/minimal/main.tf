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

module "hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway/hub?ref=<version>"

  application  = "platform"
  environment  = "prod"
  name         = "hub"
  route_tables = ["shared"]

  attachments = {
    orders = {
      id           = "tgw-attach-0123456789abcdef0"
      route_table  = "shared"
      propagate_to = ["shared"]
    }
  }
}
