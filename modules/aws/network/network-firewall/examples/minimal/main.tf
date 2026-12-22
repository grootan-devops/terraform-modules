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

module "network_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/network-firewall?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "egress"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d7ad3d5-8f4c-4a1e-9c7a-3e2f5b6c7d8e"

  firewall = {
    vpc_id = "vpc-0123456789abcdef0"
    subnet_mappings = {
      a = { subnet_id = "subnet-0123456789abcdef0" }
      b = { subnet_id = "subnet-0123456789abcdef1" }
    }
  }
}

output "endpoint_ids" {
  description = "Firewall endpoint ID per Availability Zone, for the route tables."
  value       = module.network_firewall.endpoint_ids
}
