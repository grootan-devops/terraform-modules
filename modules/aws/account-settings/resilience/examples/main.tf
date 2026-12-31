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

provider "aws" {
  alias  = "spare"
  region = "eu-central-1"
}

module "resilience_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "account"

  autoshift_notifications = true
  safety_lever            = { stop_all = true, reason = "No failure tests before the sale" }
}

module "resilience_settings_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/resilience?ref=<version>"
  providers = { aws = aws.spare }

  application = "platform"
  environment = "prod"
  name        = "account"
}
