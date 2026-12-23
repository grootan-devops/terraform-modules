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

provider "aws" {
  alias  = "orders"
  region = "us-east-1"

  assume_role {
    role_arn = "arn:aws:iam::444455556666:role/terraform"
  }
}

module "monitoring" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "monitoring"

  sink = { allowed_sources = ["444455556666"] }
}

module "orders" {
  source    = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/cross-account-observability?ref=<version>"
  providers = { aws = aws.orders }

  application = "orders"
  environment = "prod"
  name        = "monitoring"

  links = { monitoring = { sink_arn = module.monitoring.sink_arn } }
}
