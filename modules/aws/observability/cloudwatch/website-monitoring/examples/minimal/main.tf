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

module "website_monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/website-monitoring?ref=<version>"

  application     = "orders"
  environment     = "prod"
  name            = "shop"
  artifact_bucket = "orders-prod-canary-results"
  kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  canaries = {
    home = { zip_file = "home-v1.zip" }
  }

  app_monitors = {
    shop = {
      domains          = ["shop.example.com"]
      identity_pool_id = "us-east-1:1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
    }
  }
}
