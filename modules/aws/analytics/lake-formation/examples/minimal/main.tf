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
  region = "eu-west-1"
}

module "data_access" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/lake-formation?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "lake"

  grants = {
    analysts = {
      to              = { analysts = "arn:aws:iam::111122223333:role/analysts" }
      database        = "gold"
      tables          = ["customers"]
      without_columns = ["email"]
    }
  }
}
