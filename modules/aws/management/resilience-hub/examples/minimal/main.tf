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
  environment = "dev"

  policies = {
    core = {
      tier     = "CoreServices"
      az       = { rpo = "1h", rto = "1h" }
      hardware = { rpo = "1h", rto = "1h" }
      software = { rpo = "1h", rto = "1h" }
    }
  }
}

output "policy_arns" {
  value = module.resilience_hub.policy_arns
}
