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
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/api-gateway/rest?ref=<version>"

  application = "shop"
  environment = "prod"
  name        = "orders"

  functions = {
    orders = { arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-prod-orders:live" }
  }

  routes = {
    "GET /orders" = { authorizer = "iam", function = "orders" }
  }

  endpoint = { vpc_endpoints = { shop = "vpce-0a1b2c3d4e5f60718" } }
}
