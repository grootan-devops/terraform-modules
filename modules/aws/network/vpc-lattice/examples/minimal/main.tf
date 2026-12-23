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

module "lattice" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-lattice?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "lattice"

  service_network = {
    vpcs = { app = { vpc_id = "vpc-0123456789abcdef0", security_group_ids = ["sg-0123456789abcdef0"] } }
  }

  services = {
    prices = {
      target_groups = { function = { type = "LAMBDA", targets = { live = { id = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-prices" } } } }
      listeners     = { https = { forward = { function = 100 } } }
    }
  }
}
