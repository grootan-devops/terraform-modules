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

module "orders_pipe" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/pipe?ref=<version>"

  application  = "shop"
  environment  = "dev"
  name         = "orders"
  kms_key_arn  = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"
  event_source = { arn = "arn:aws:sqs:us-east-1:111122223333:shop-dev-orders" }
  target       = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-orders" }
}
