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

module "orders_cache" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/database/dax?ref=<version>"

  application        = "shop"
  environment        = "dev"
  name               = "orders"
  node_type          = "dax.r7i.large"
  subnet_ids         = ["subnet-0a1b2c3d4e5f60001", "subnet-0a1b2c3d4e5f60002", "subnet-0a1b2c3d4e5f60003"]
  security_group_ids = ["sg-0a1b2c3d4e5f60001"]

  tables = {
    orders = { arn = "arn:aws:dynamodb:us-east-1:111122223333:table/shop-dev-orders" }
  }
}
