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

module "image_rules" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/eventbridge/rules?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "images"

  rules = {
    image-pushed = {
      pattern = jsonencode({
        source        = ["aws.ecr"]
        "detail-type" = ["ECR Image Action"]
        detail        = { "action-type" = ["PUSH"], result = ["SUCCESS"] }
      })

      targets = {
        deploy = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-deploy" }
      }
    }
  }
}
