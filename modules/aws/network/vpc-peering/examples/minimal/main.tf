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

provider "aws" {
  alias  = "accepter"
  region = "us-west-2"
}

# Cross-Region peering between two VPCs in the same account (accepter.account_id unset). The accepter
# provider alias targets accepter.region with the same credentials.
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
    region     = "us-west-2"
  }
}

output "peering_connection_id" {
  description = "VPC peering connection ID."
  value       = module.peering.id
}
