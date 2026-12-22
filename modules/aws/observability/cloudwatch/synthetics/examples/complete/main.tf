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

module "checkout_canary" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/synthetics?ref=<version>"

  application          = "shop"
  environment          = "prod"
  name                 = "checkout"
  kms_key_arn          = "arn:aws:kms:us-east-1:111122223333:key/1234abcd-12ab-34cd-86ef-1234567890ab"
  artifact_s3_location = "s3://shop-prod-canary-artifacts/checkout"
  runtime_version      = "syn-nodejs-puppeteer-9.1"
  schedule_expression  = "rate(5 minutes)"
  memory_in_mb         = 1024
  timeout_in_seconds   = 240
  active_tracing       = true
  start_canary         = true

  code = {
    s3_bucket  = "shop-prod-canary-scripts"
    s3_key     = "checkout/canary.zip"
    s3_version = "3sL4kqtJlcpXroDTDmJ6yzd1XbUZ1VN1"
    handler    = "index.handler"
  }

  environment_variables = {
    TARGET_URL = "https://shop.example.com/checkout"
  }

  success_retention_days = 14
  failure_retention_days = 31

  tags = {
    Team = "platform"
  }
}

output "canary_arn" {
  value = module.checkout_canary.arn
}

output "canary_role_arn" {
  value = module.checkout_canary.role_arn
}
