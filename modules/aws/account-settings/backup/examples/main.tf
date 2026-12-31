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

module "backup_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "backup"
  services        = { VirtualMachine = false, "Storage Gateway" = false, Timestream = true }
  full_management = { EFS = true }
  organization    = { cross_account_backup = true, delegated_administrator = true, multi_party_approval = true }
}

module "backup_settings_spare" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"
  providers = { aws = aws.spare }

  application = "platform"
  environment = "prod"
  name        = "backup-spare"
  services    = { Timestream = true }
}
