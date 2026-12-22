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

variable "ops_item_sns_topic_arn" {
  description = "SNS topic from the caller's notification stack that receives OpsItem updates."
  type        = string
}

# Recommended configuration is applied to the group's resources and OpsItems are
# opened for detected problems. Automatic configuration is still opt-in.
module "app_insights" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/application-insights?ref=<version>"

  application         = "orders"
  environment         = "prod"
  name                = "api"
  resource_group_name = "orders-prod-api"

  tags = {
    Owner = "platform"
  }

  auto_config_enabled    = true
  auto_create            = true
  cwe_monitor_enabled    = true
  ops_center_enabled     = true
  ops_item_sns_topic_arn = var.ops_item_sns_topic_arn
}

output "application_arn" {
  value = module.app_insights.arn
}
