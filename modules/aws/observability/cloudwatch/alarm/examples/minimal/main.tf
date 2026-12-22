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

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "dev"
  name          = "api"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-dev-alerts"

  alarms = {
    queue_depth = {
      description         = "Messages are waiting in orders-dev-api. Check that the consumer is running."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      statistic           = "Maximum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 100
      dimensions = {
        QueueName = "orders-dev-api"
      }
    }
  }
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.alarms.alarm_arns
}
