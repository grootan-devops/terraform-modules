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

data "aws_caller_identity" "current" {}

# Turns on EC2 and ECR scanning for the calling account in eu-west-1. Scanning is charged per
# resource scanned.
module "inspector" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/inspector?ref=<version>"

  application = "orders"
  environment = "dev"
  name        = "scan"
  enabler = {
    create         = true
    account_ids    = [data.aws_caller_identity.current.account_id]
    resource_types = ["EC2", "ECR"]
  }
}

output "enabled_resource_types" {
  description = "Account ID to enabled scan types."
  value       = module.inspector.enabled_resource_types
}
