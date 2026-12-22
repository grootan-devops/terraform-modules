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

# Hub with a production and a shared route table. The production VPC propagates into the shared table,
# the shared VPC propagates into the production table, and a blackhole keeps a retired range closed.
# The hub is shared to the organization through RAM.
module "transit_gateway" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/transit-gateway?ref=<version>"

  application = "network"
  environment = "prod"
  name        = "hub"
  description = "Regional hub for production workloads"

  amazon_side_asn                = 64513
  auto_accept_shared_attachments = "disable"
  dns_support                    = "enable"

  route_tables = {
    prod = {}
    shared = {
      tags = { Tier = "shared" }
    }
  }

  vpc_attachments = {
    app = {
      vpc_id       = "vpc-0123456789abcdef0"
      subnet_ids   = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1", "subnet-0123456789abcdef2"]
      route_table  = "prod"
      propagate_to = ["shared"]
    }
    services = {
      vpc_id       = "vpc-0123456789abcdef1"
      subnet_ids   = ["subnet-0123456789abcdef3", "subnet-0123456789abcdef4"]
      route_table  = "shared"
      propagate_to = ["prod"]
    }
  }

  routes = {
    retired-range = {
      route_table            = "prod"
      destination_cidr_block = "10.200.0.0/16"
      blackhole              = true
    }
  }

  ram = {
    create                    = true
    allow_external_principals = false
    principals                = ["arn:aws:organizations::111122223333:organization/o-exampleorgid"]
  }

  tags = {
    CostCentre = "network"
  }
}

output "route_table_ids" {
  description = "Route table IDs keyed by name."
  value       = module.transit_gateway.route_table_ids
}

output "ram_resource_share_arn" {
  description = "ARN of the RAM share of the hub."
  value       = module.transit_gateway.ram_resource_share_arn
}
