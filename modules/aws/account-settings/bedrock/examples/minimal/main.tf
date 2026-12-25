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

module "bedrock_account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/account-settings/bedrock?ref=<version>"

  application     = "platform"
  environment     = "prod"
  name            = "ai"
  encryption      = "aws_key"
  invocation_logs = { create = true }
}
