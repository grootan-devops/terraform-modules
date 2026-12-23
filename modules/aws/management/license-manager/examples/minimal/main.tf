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

module "licenses" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/license-manager?ref=<version>"

  application = "platform"
  environment = "prod"
  name        = "licenses"

  licenses = {
    windows = { counting_type = "Core", count = 64 }
  }
}
