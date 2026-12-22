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

# One hub with one VPC attachment, associated with one route table.
module "transit_gateway" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway?ref=<version>"

  application = "network"
  environment = "dev"
  name        = "hub"

  route_tables = {
    main = {}
  }

  vpc_attachments = {
    app = {
      vpc_id      = "vpc-0123456789abcdef0"
      subnet_ids  = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
      route_table = "main"
    }
  }
}

output "transit_gateway_id" {
  description = "Transit gateway ID."
  value       = module.transit_gateway.id
}
