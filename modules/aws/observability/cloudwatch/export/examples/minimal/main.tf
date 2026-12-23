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

module "export" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/export?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "website"

  log_sources = {
    cdn = {
      resource_arn = "arn:aws:cloudfront::111122223333:distribution/E1A2B3C4D5E6F7"
      log_type     = "ACCESS_LOGS"
    }
  }

  log_destinations = {
    logs = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/shop/prod/cdn" }
  }

  log_deliveries = {
    cdn-logs = { source = "cdn", destination = "logs" }
  }
}
