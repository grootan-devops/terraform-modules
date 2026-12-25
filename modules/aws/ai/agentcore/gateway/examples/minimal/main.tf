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

module "tools" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/ai/agentcore/gateway?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "tools"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"

  targets = {
    orders = {
      lambda = {
        arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders"
        tools = {
          list_orders = { description = "Lists the open orders of the shop." }
        }
      }
    }
  }
}
