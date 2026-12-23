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
  region = "eu-central-1"
}

module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application            = "platform"
  environment            = "prod"
  name                   = "remote-access"
  server_certificate_arn = "arn:aws:acm:eu-central-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"
  client_cidr            = "172.16.0.0/22"

  authentication = {
    saml = { provider_arn = "arn:aws:iam::111122223333:saml-provider/platform-prod-login-vpn" }
  }

  vpc = {
    id                 = "vpc-0123456789abcdef0"
    subnet_ids         = { eu-central-1a = "subnet-0123456789abcdef0", eu-central-1b = "subnet-0123456789abcdef1" }
    security_group_ids = ["sg-0123456789abcdef0"]
  }
}
