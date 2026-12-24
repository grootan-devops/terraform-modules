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

module "recovery" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/arc?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "recovery"

  zonal_autoshift = {
    web = {
      resource_arn       = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef"
      outcome_alarm_arns = ["arn:aws:cloudwatch:eu-west-1:111122223333:alarm:shop-dev-web-errors"]
    }
  }
}
