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

# A role that the listed accounts in the same organization may assume.
module "read_only_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/cross-account-role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "auditor"

  trust = {
    account_ids = ["111122223333", "444455556666"]
  }

  managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
}

output "role_arn" {
  value = module.read_only_role.arn
}
