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

module "dns_firewall" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/route53/dns-firewall?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "dns"

  rule_groups = {
    baseline = {
      rules = {
        blocked = { priority = 100, action = "ALERT", domains = ["example.com", "*.example.com"] }
      }
    }
  }

  associations = {
    app = { vpc_id = "vpc-0123456789abcdef0", rule_group = "baseline", priority = 101 }
  }
}
