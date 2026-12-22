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
  description = "ARN of a customer managed symmetric key in us-east-1 whose policy lets logs.us-east-1.amazonaws.com use it for the connection log group (see the module README)."
  type        = string
}

# Contractor endpoint with mutual TLS (client certificates from ACM), full-tunnel routing for the
# contractor network, two authorization rules, and 365-day connection log retention.
module "client_vpn" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/client-vpn?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "contractors"
  kms_key_arn = var.kms_key_arn

  subnet_ids             = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  security_group_ids     = ["sg-0123456789abcdef0", "sg-0123456789abcdef1"]
  client_cidr_block      = "172.16.0.0/20"
  server_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  authentication = {
    type                       = "certificate"
    root_certificate_chain_arn = "arn:aws:acm:us-east-1:111122223333:certificate/1d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0f"
  }

  split_tunnel          = false
  session_timeout_hours = 8
  transport_protocol    = "tcp"
  vpn_port              = 443
  dns_servers           = ["10.0.0.2"]

  logging = {
    retention_in_days = 365
  }

  authorization_rules = {
    app-vpc = {
      target_cidr = "10.0.0.0/16"
      description = "Application VPC"
    }
    shared-services = {
      target_cidr = "10.10.0.0/16"
      description = "Shared services"
    }
  }

  routes = {
    app-vpc = {
      destination_cidr = "10.0.0.0/16"
      target_subnet_id = "subnet-0123456789abcdef0"
    }
    shared-services = {
      destination_cidr = "10.10.0.0/16"
      target_subnet_id = "subnet-0123456789abcdef1"
    }
  }

  tags = {
    CostCentre = "contractors"
  }
}

output "endpoint_id" {
  description = "Client VPN endpoint ID."
  value       = module.client_vpn.id
}

output "dns_name" {
  description = "DNS name clients connect to."
  value       = module.client_vpn.dns_name
}
