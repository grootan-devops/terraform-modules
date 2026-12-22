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

module "orders_dev_account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/org/account?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  email       = "aws-shop-dev-orders@example.com"
  parent_id   = "r-ab12"
}

output "account_id" {
  value = module.orders_dev_account.account_id
}
