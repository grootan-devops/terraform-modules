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

module "flow_monitor" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/networkflow-monitor?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "network"
  scope_arn   = "arn:aws:ec2:us-east-1:111122223333:vpc/vpc-0123456789abcdef0"
}

output "monitor_arn" {
  value = module.flow_monitor.arn
}
