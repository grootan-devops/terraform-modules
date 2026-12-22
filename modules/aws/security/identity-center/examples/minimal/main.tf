terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}

# The provider Region must be the IAM Identity Center home Region; the module looks up the
# instance there.
provider "aws" {
  region = "us-east-1"
}

module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "workforce"

  permission_sets = {
    ReadOnly = {
      managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"]
    }
  }

  account_assignments = {
    engineers-readonly-workload = {
      permission_set_key = "ReadOnly"
      principal_type     = "GROUP"
      principal_id       = "f81d4fae-7dec-11d0-a765-00a0c91e6bf6"
      account_id         = "123456789012"
    }
  }
}

output "permission_set_arns" {
  value = module.identity_center.permission_set_arns
}
