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

module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "edge"

  listeners = {
    web = {
      port_ranges = [{ from_port = 443 }]
      endpoint_groups = {
        ireland = {
          region = "eu-west-1"
          endpoints = {
            alb = { id = "arn:aws:elasticloadbalancing:eu-west-1:111122223333:loadbalancer/app/shop-dev-web/1a2b3c4d5e6f7a8b" }
          }
        }
      }
    }
  }
}

output "dns_name" {
  description = "Point your alias record at this name."
  value       = module.global_accelerator.dns_name
}
