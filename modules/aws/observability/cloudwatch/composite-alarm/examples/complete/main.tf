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

# Child alarms notify nobody; only the composites below page, so one incident sends one message.
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "api"

  alarms = {
    error_rate = {
      description         = "5xx responses on the orders load balancer. Composite input only; see orders-prod-health-api."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HTTPCode_ELB_5XX_Count"
      statistic           = "Sum"
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      treat_missing_data  = "notBreaching"
      alarm_actions       = []
      ok_actions          = []
      dimensions = {
        LoadBalancer = "app/orders-prod/0123456789abcdef"
      }
    }

    latency_p99 = {
      description         = "p99 latency above 2 seconds. Composite input only; see orders-prod-health-api."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "TargetResponseTime"
      extended_statistic  = "p99"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanThreshold"
      threshold           = 2
      alarm_actions       = []
      ok_actions          = []
      dimensions = {
        LoadBalancer = "app/orders-prod/0123456789abcdef"
      }
    }

    queue_depth = {
      description         = "Orders queue backlog. Composite input only; see orders-prod-health-api."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 5
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1000
      alarm_actions       = []
      ok_actions          = []
      dimensions = {
        QueueName = "orders-prod-api"
      }
    }

    deploy_in_progress = {
      description         = "A deployment is running. Used only to suppress composite actions."
      namespace           = "Orders/Deploy"
      metric_name         = "InProgress"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      treat_missing_data  = "notBreaching"
      alarm_actions       = []
      ok_actions          = []
    }
  }
}

module "composite_alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/composite-alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "health"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"

  tags = {
    Team = "payments"
  }

  alarms = {
    api = {
      description = "The orders API is degraded: errors or latency together with a queue backlog. Follow the orders runbook, section API degraded."
      alarm_rule  = "(ALARM(errors) OR ALARM(latency)) AND ALARM(backlog)"
      child_alarms = {
        errors  = module.alarms.alarm_arns["error_rate"]
        latency = module.alarms.alarm_arns["latency_p99"]
        backlog = module.alarms.alarm_arns["queue_depth"]
      }
      alarm_actions = [
        "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts",
        "arn:aws:ssm:us-east-1:111122223333:opsitem:2#CATEGORY=Availability",
      ]
      actions_suppressor = {
        alarm            = module.alarms.alarm_arns["deploy_in_progress"]
        wait_period      = 120
        extension_period = 300
      }
    }

    any_two = {
      description = "Two or more API signals are in ALARM. Check the orders dashboard first."
      alarm_rule  = "AT_LEAST(2, ALARM, (errors, latency, backlog))"
      child_alarms = {
        errors  = module.alarms.alarm_arns["error_rate"]
        latency = module.alarms.alarm_arns["latency_p99"]
        backlog = module.alarms.alarm_arns["queue_depth"]
      }
      ok_actions                = []
      insufficient_data_actions = ["arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"]
    }
  }
}

output "alarm_arns" {
  description = "Composite alarm key to ARN."
  value       = module.composite_alarms.alarm_arns
}

output "alarm_names" {
  description = "Composite alarm key to name."
  value       = module.composite_alarms.alarm_names
}
