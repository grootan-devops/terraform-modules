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

# The OU comes from security/org/ou at the root of the stack. Placeholder ID shown.
locals {
  workloads_ou_id = "ou-ab12-cdef3456"
  known_emails    = ["aws-shop-prod-legacy@example.com"]
}

module "orders_prod_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/account?ref=<version>"

  application       = "shop"
  environment       = "prod"
  name              = "orders"
  email             = "aws-shop-prod-orders@example.com"
  parent_id         = local.workloads_ou_id
  role_name         = "OrganizationAccountAccessRole"
  close_on_deletion = false
  reserved_emails   = local.known_emails

  tags = {
    Team = "orders"
  }
}

output "account_id" {
  value = module.orders_prod_account.account_id
}

output "account_arn" {
  value = module.orders_prod_account.arn
}
