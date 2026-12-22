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

# An internal load balancer with access logs, its own security group (no rules yet) and no listeners.
module "alb" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "api"

  network = {
    vpc_id     = "vpc-0123456789abcdef0"
    subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
  }

  # A caller-owned bucket that uses SSE-S3 and allows access_logs_bucket_policy_statement_json.
  access_logs = {
    bucket = "shop-dev-alb-logs"
  }
}

output "dns_name" {
  value = module.alb.dns_name
}
