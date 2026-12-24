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

module "orders_api" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/http?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"

  routes = {
    "GET /orders" = {
      lambda     = { arn = "arn:aws:lambda:us-east-1:111122223333:function:list-orders" }
      authorizer = "iam"
    }
  }
}
