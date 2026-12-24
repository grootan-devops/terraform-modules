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

module "resolver" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/resolver?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "dns"

  vpc_settings = {
    main = { vpc_id = "vpc-0123456789abcdef0", dnssec_validation = true }
  }
}
