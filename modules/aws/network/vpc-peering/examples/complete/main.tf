terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# Requester account: the stack's own credentials.
provider "aws" {
  region = "us-east-1"
}

# Accepter account: a role in the other account that may accept the peering, create routes and set
# the accepter's peering options there.
provider "aws" {
  alias  = "accepter"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/network-peering-accepter"
  }
}

# Cross-account peering with routes in both directions and private DNS resolution on both sides.
# Each route must sit inside the peer's CIDR. Both VPCs must have DNS hostnames and DNS resolution
# enabled for dns_resolution to take effect.
module "peering" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc-peering?ref=<version>"

  providers = {
    aws          = aws
    aws.accepter = aws.accepter
  }

  application = "shop"
  environment = "prod"
  name        = "core-to-data"

  requester = {
    vpc_id     = "vpc-0123456789abcdef0"
    cidr_block = "10.0.0.0/16"
  }

  accepter = {
    vpc_id     = "vpc-0123456789abcdef1"
    cidr_block = "10.1.0.0/16"
    region     = "us-east-1"
    account_id = "444455556666"
  }

  dns_resolution = {
    requester = true
    accepter  = true
  }

  routes = {
    core-to-data-private = {
      side                   = "requester"
      route_table_id         = "rtb-0123456789abcdef0"
      destination_cidr_block = "10.1.0.0/20"
    }
    data-to-core = {
      side                   = "accepter"
      route_table_id         = "rtb-0123456789abcdef1"
      destination_cidr_block = "10.0.0.0/16"
    }
  }

  tags = {
    CostCentre = "platform"
  }
}

output "peering_connection_id" {
  description = "VPC peering connection ID."
  value       = module.peering.id
}

output "accept_status" {
  description = "Acceptance status of the peering connection."
  value       = module.peering.accept_status
}
