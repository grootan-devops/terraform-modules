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

module "account" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/iam/account?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "core"

  account_alias = {
    enabled = true
    name    = "my-company-prod"
  }

  password_policy = {
    enabled                  = true
    minimum_length           = 16
    require_lowercase        = true
    require_uppercase        = true
    require_numbers          = true
    require_symbols          = true
    reuse_prevention         = 24
    max_age_days             = 90
    admin_reset_when_expired = false
    users_can_change         = true
  }

  sts_token_version           = "v2Token"
  outbound_federation_enabled = true

  organization_features = ["RootCredentialsManagement", "RootSessions"]
}

output "issuer_url" {
  description = "Issuer URL for the service outside AWS to trust."
  value       = module.account.outbound_federation_issuer_url
}
