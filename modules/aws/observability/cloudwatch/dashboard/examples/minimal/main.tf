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

module "dashboard" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/dashboard?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  dashboards = {
    overview = {
      widgets = [
        {
          title = "Messages waiting"
          metrics = [
            { namespace = "AWS/SQS", name = "ApproximateNumberOfMessagesVisible", dimensions = { QueueName = "orders-prod-api" }, stat = "Maximum" },
          ]
        },
      ]
    }
  }
}
