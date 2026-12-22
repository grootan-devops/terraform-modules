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

module "resilience_hub" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/resilience-hub?ref=<version>"

  application = "shop"
  environment = "prod"

  policies = {
    checkout = {
      tier                     = "MissionCritical"
      description              = "Checkout path: zero-data-loss within a Region, 15 minutes across Regions."
      data_location_constraint = "SameCountry"
      az                       = { rpo = "5m", rto = "15m" }
      hardware                 = { rpo = "5m", rto = "15m" }
      software                 = { rpo = "15m", rto = "30m" }
      region                   = { rpo = "15m", rto = "1h" }
    }
    reporting = {
      tier     = "NonCritical"
      az       = { rpo = "24h", rto = "24h" }
      hardware = { rpo = "24h", rto = "24h" }
      software = { rpo = "24h", rto = "24h" }
    }
  }

  tags = {
    CostCenter = "platform"
  }
}

output "policy_arns" {
  value = module.resilience_hub.policy_arns
}
