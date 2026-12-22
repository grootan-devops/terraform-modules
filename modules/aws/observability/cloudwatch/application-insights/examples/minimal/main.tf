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

# The resource group is created by the caller (or by another stack) and holds the
# resources to monitor. Application Insights creates its own alarms and dashboards.
module "app_insights" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/application-insights?ref=<version>"

  application         = "orders"
  environment         = "dev"
  name                = "api"
  resource_group_name = "orders-dev-api"
}

output "application_arn" {
  value = module.app_insights.arn
}
