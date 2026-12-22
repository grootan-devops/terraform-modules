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

module "rum" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/rum?ref=<version>"

  application         = "shop"
  environment         = "prod"
  name                = "web"
  domain              = "shop.example.com"
  identity_pool_arn   = "arn:aws:cognito-identity:us-east-1:111122223333:identitypool/us-east-1:1a2b3c4d-1111-2222-3333-444455556666"
  guest_role_arn      = "arn:aws:iam::111122223333:role/shop-prod-rum-guest"
  session_sample_rate = 0.05
  telemetries         = ["errors", "performance", "http"]
  enable_xray         = true
  included_pages      = ["https://shop.example.com/*"]
  excluded_pages      = ["https://shop.example.com/health"]

  tags = {
    Team = "platform"
  }
}

output "app_monitor_id" {
  value = module.rum.id
}
