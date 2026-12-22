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

# OIDC provider for a GitHub Actions issuer.
module "ci_identity_provider" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "ci"

  oidc = {
    create     = true
    url        = "https://token.actions.githubusercontent.com"
    client_ids = ["sts.amazonaws.com"]
  }
}

output "oidc_provider_arn" {
  value = module.ci_identity_provider.oidc_provider_arn
}
