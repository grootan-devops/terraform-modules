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

module "peering" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = { aws.accepter = aws }

  application = "shop"
  environment = "prod"
  name        = "app-to-data"

  requester = {
    vpc_id      = "vpc-0123456789abcdef0"
    cidr_blocks = ["10.10.0.0/16"]
    routes      = { route_table_ids = { private = "rtb-0123456789abcdef0" } }
  }

  accepter = {
    vpc_id      = "vpc-0123456789abcdef1"
    cidr_blocks = ["10.20.0.0/16"]
    routes      = { route_table_ids = { private = "rtb-0123456789abcdef1" } }
  }
}
