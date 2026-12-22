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

# One GWLB across two Availability Zones, one GENEVE target group, its listener and an endpoint
# service that accepts no consumer until allowed_principals is set.
module "gwlb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/gwlb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "inspect"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0aaaaaaaaaaaaaaa1", "subnet-0bbbbbbbbbbbbbbb2"]
  }

  target_groups = {
    appliances = {}
  }

  listener = {
    target_group = "appliances"
  }
}

output "endpoint_service_name" {
  description = "Service name consumers use for their GatewayLoadBalancer VPC endpoints."
  value       = module.gwlb.endpoint_service_name
}

output "target_group_arns" {
  description = "Target group ARNs to pass to the appliance Auto Scaling group."
  value       = module.gwlb.target_group_arns
}
