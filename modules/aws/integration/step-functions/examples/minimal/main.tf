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

module "order_flow" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/step-functions?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "order-flow"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/1a2b3c4d-1a2b-4c3d-8e4f-1a2b3c4d5e6f"

  definition = jsonencode({
    StartAt = "ChargeCard"

    States = {
      ChargeCard = {
        Type       = "Task"
        Resource   = "arn:aws:states:::lambda:invoke"
        Parameters = { FunctionName = "arn:aws:lambda:us-east-1:111122223333:function:charge-card", "Payload.$" = "$" }
        End        = true
      }
    }
  })

  access = {
    functions = ["arn:aws:lambda:us-east-1:111122223333:function:charge-card"]
  }
}
