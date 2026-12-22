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

module "identity_center" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-center?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"

  permission_sets = {
    ReadOnly = { managed_policy_arns = ["arn:aws:iam::aws:policy/ReadOnlyAccess"] }
  }

  account_access = {
    developers = {
      groups          = ["developers"]
      permission_sets = ["ReadOnly"]
      accounts        = ["111122223333"]
    }
  }
}
