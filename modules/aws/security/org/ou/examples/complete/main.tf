terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# Run from the management account of the organization.
provider "aws" {
  region = "us-east-1"
}

module "org_ou" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/ou?ref=<version>"

  application = "shop"
  environment = "prod"
  parent_id   = "r-ab12"

  organizational_units = {
    Security  = {}
    Workloads = {}
    Production = {
      parent = "Workloads"
    }
    Sandbox = {
      parent = "Workloads"
    }
  }

  tags = {
    Team = "platform"
  }
}

# Accounts are placed with security/org/account, using a key from ou_ids.
output "ou_ids" {
  value = module.org_ou.ou_ids
}
