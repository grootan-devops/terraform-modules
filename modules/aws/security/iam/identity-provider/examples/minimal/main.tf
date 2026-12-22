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

module "identity_providers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ci"

  oidc_providers = {
    github = { url = "https://token.actions.githubusercontent.com" }
  }
}
