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

module "resilience" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/resilience-hub?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "app"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"

  policies = {
    tier1 = { availability_target = 99.9 }
  }

  services = {
    api = {
      regions = ["us-east-1"]
      policy  = "tier1"
      sources = { app = { tags = { Application = ["orders"], Environment = ["prod"] } } }
    }
  }
}
