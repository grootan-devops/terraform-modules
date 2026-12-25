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

module "orders" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/analytics/pipeline?ref=<version>"

  application = "shop"
  environment = "dev"
  name        = "orders"
  kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"

  triggers = {
    nightly = { schedule = { expression = "cron(0 2 * * ? *)" } }
  }

  stages = [
    {
      name  = "extract"
      steps = { website = { lambda = { arn = "arn:aws:lambda:eu-west-1:111122223333:function:shop-dev-scraper:live" } } }
    },
    {
      name  = "clean"
      steps = { orders = { glue_job = { name = "shop-dev-lake-orders" } } }
    },
  ]
}
