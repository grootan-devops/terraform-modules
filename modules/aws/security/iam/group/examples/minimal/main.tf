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

module "group" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/group?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "support"

  managed_policy_arns = {
    read_only = "arn:aws:iam::aws:policy/ReadOnlyAccess"
  }
}
