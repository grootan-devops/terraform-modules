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

# Monitoring account: one sink that accepts links from two source accounts.
module "observability_sink" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"

  sink = {
    create             = true
    source_account_ids = ["111122223333", "444455556666"]
  }
}

output "sink_arn" {
  value = module.observability_sink.sink_arn
}
