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

module "composite_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/composite-alarm?ref=<version>"

  application   = "orders"
  environment   = "dev"
  name          = "health"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"

  alarms = {
    api = {
      description = "The orders API is failing outside a deploy. Check the API logs, then the last change."
      alarm_rule  = "ALARM(errors) AND NOT ALARM(deploy)"
      child_alarms = {
        errors = "orders-dev-api-error_rate"
        deploy = "orders-dev-api-deploy_in_progress"
      }
    }
  }
}

output "alarm_arns" {
  description = "Composite alarm key to ARN."
  value       = module.composite_alarms.alarm_arns
}
