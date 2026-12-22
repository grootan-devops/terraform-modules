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

module "organization" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/organization?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "org"

  organizational_units = ["security", "workloads", "workloads/prod"]

  accounts = {
    orders-prod = { email = "aws-orders-prod@example.com", ou = "workloads/prod" }
  }

  policies = {
    protect-organization = {
      ous        = ["workloads"]
      statements = { DenyLeave = { actions = ["organizations:LeaveOrganization"] } }
    }
  }
}
