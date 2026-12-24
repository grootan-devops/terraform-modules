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

module "backup_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/backup?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "backup"

}
