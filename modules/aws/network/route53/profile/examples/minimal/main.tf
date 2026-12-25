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

module "dns" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/profile?ref=<version>"

  application   = "platform"
  environment   = "dev"
  name          = "dns"
  private_zones = { corp = "arn:aws:route53:::hostedzone/Z0123456789ABCDEFGHIJ" }
  vpcs          = { shop = "vpc-0123456789abcdef0", tools = "vpc-0123456789abcdef1" }
}
