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

variable "kms_key_arn" {
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets logs.us-east-1.amazonaws.com use it for /aws/clientvpn/shop-prod-staff (see the module README)."
  type        = string
}

# Staff VPN with SAML sign-in, split tunnel, and access to the VPC.
module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "staff"
  kms_key_arn = var.kms_key_arn

  subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids     = ["sg-0123456789abcdef0"]
  client_cidr_block      = "172.16.0.0/22"
  server_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  authentication = {
    type              = "federated"
    saml_provider_arn = "arn:aws:iam::111122223333:saml-provider/staff-idp"
  }

  authorization_rules = {
    vpc = {
      target_cidr = "10.0.0.0/16"
    }
  }
}

output "dns_name" {
  description = "DNS name clients connect to."
  value       = module.client_vpn.dns_name
}
