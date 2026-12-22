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

# The identity pool is created by the caller (for example cognito at the stack root).
module "rum" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/rum?ref=<version>"

  application       = "shop"
  environment       = "dev"
  name              = "web"
  domain            = "dev.shop.example.com"
  identity_pool_arn = "arn:aws:cognito-identity:us-east-1:111122223333:identitypool/us-east-1:1a2b3c4d-1111-2222-3333-444455556666"
}

output "app_monitor_id" {
  value = module.rum.id
}
