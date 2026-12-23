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

module "ram" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/ram?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "shares"

  shares = {
    network = {
      resource_arns = ["arn:aws:ec2:us-east-1:111122223333:transit-gateway/tgw-0123456789abcdef0"]
      share_with    = ["444455556666", "777788889999"]
    }
  }
}
