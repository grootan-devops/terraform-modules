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

module "vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpn?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "offices"
  target      = { type = "transit_gateway", transit_gateway_id = "tgw-0123456789abcdef0" }

  connections = {
    berlin = {
      ip_address           = "198.51.100.10"
      bgp_asn              = 65010
      preshared_key_secret = { arn = "arn:aws:secretsmanager:eu-west-1:111122223333:secret:vpn/berlin-AbCdEf" }
    }
  }
}
