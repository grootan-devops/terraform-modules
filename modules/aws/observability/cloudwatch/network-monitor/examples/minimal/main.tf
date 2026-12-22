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

module "network_monitor" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/network-monitor?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "core"

  probes = {
    orders_api = {
      source_subnet_arn = "arn:aws:ec2:us-east-1:111122223333:subnet/subnet-0123456789abcdef0"
      destination       = "10.20.0.15"
      protocol          = "TCP"
      destination_port  = 443
    }
  }
}

output "monitor_arn" {
  value = module.network_monitor.arn
}
