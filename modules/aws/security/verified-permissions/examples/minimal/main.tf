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

module "authz" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/verified-permissions?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "authz"
}

output "policy_store_id" {
  value = module.authz.policy_store_id
}
