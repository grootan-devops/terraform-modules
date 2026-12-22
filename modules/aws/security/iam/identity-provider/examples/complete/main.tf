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

module "identity_providers" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/identity-provider?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "sso"
  tags        = { Team = "platform" }

  oidc_providers = {
    github = {
      url         = "https://token.actions.githubusercontent.com"
      client_ids  = ["sts.amazonaws.com"]
      thumbprints = []
    }

    gitlab = {
      url        = "https://gitlab.com"
      client_ids = ["https://gitlab.com"]
    }
  }

  saml_providers = {
    okta = { metadata_document = var.okta_metadata }
  }
}

module "deploy_role" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/role?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "deploy"

  trusted_oidc = {
    github = {
      provider_arn = module.identity_providers.oidc_provider_arns["github"]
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
    okta = { provider_arn = module.identity_providers.saml_provider_arns["okta"] }
  }
}
