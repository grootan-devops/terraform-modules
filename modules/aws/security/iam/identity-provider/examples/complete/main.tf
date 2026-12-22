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

variable "okta_metadata" {
  description = "SAML metadata XML downloaded from Okta."
  type        = string
}

module "github" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "github"
  tags        = { Team = "platform" }

  oidc = {
    url         = "https://token.actions.githubusercontent.com"
    client_ids  = ["sts.amazonaws.com"]
    thumbprints = []
  }
}

module "okta" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "okta"

  saml = {
    metadata_document = var.okta_metadata
  }
}

module "deploy_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "deploy"

  trusted_oidc = {
    github = {
      provider_arn = module.github.arn
      subjects     = ["repo:my-org/my-repo:ref:refs/heads/main"]
    }
  }
}

module "support_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "support"

  trusted_saml = {
    okta = { provider_arn = module.okta.arn }
  }
}
