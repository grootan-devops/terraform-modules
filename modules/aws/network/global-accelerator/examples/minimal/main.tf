terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# Global Accelerator's control plane and metrics are in us-west-2, so the module needs a
# provider in that Region. The endpoints can be in any Region.
provider "aws" {
  region = "us-west-2"
}

# One TCP listener on 443 in front of an Application Load Balancer in us-east-1, with flow
# logs to a bucket you own. Merge flow_logs_bucket_policy_json into that bucket's policy.
module "global_accelerator" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/global-accelerator?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "edge"

  listeners = {
    https = {
      protocol    = "TCP"
      port_ranges = [{ from_port = 443, to_port = 443 }]
      endpoint_groups = {
        "us-east-1" = {
          endpoints = {
            web = { arn = "arn:aws:elasticloadbalancing:us-east-1:111122223333:loadbalancer/app/shop-dev-web/0123456789abcdef" }
          }
        }
      }
    }
  }

  flow_logs = {
    s3_bucket = "shop-dev-ga-flow-logs"
  }
}

output "dns_name" {
  value = module.global_accelerator.dns_name
}

output "ip_sets" {
  value = module.global_accelerator.ip_sets
}
