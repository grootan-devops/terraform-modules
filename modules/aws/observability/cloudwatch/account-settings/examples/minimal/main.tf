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

module "account_settings" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/account-settings?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "cloudwatch"

  log_storage_tier     = "INTELLIGENT_TIERING"
  telemetry_enrichment = true
}
