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

# One alarm per mode, per-alarm action overrides and two mute rules.
module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:orders-prod-alerts"

  tags = {
    Team = "payments"
  }

  alarms = {
    queue_depth = {
      description         = "Messages are waiting in orders-prod-api. Check that the consumer is running and scaled."
      namespace           = "AWS/SQS"
      metric_name         = "ApproximateNumberOfMessagesVisible"
      statistic           = "Maximum"
      period              = 60
      evaluation_periods  = 5
      datapoints_to_alarm = 3
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1000
      treat_missing_data  = "notBreaching"
      dimensions = {
        QueueName = "orders-prod-api"
      }
      warm_up_period_duration_in_minutes = 15
    }

    latency_p99 = {
      description                           = "p99 latency is above 2 seconds. Check the slowest dependency in the trace view."
      namespace                             = "AWS/ApplicationELB"
      metric_name                           = "TargetResponseTime"
      extended_statistic                    = "p99"
      evaluate_low_sample_count_percentiles = "ignore"
      period                                = 300
      evaluation_periods                    = 3
      comparison_operator                   = "GreaterThanThreshold"
      threshold                             = 2
      unit                                  = "Seconds"
      dimensions = {
        LoadBalancer = "app/orders-prod/0123456789abcdef"
      }
    }

    error_rate = {
      description         = "5xx rate is above 5 percent. Check the target group health and the last deploy."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 5
      evaluation_periods  = 2
      ok_actions          = []
      metric_queries = {
        e1 = {
          expression  = "m2/m1*100"
          label       = "5xx rate"
          return_data = true
        }
        m1 = {
          metric_name = "RequestCount"
          namespace   = "AWS/ApplicationELB"
          period      = 300
          stat        = "Sum"
          dimensions = {
            LoadBalancer = "app/orders-prod/0123456789abcdef"
          }
        }
        m2 = {
          metric_name = "HTTPCode_ELB_5XX_Count"
          namespace   = "AWS/ApplicationELB"
          period      = 300
          stat        = "Sum"
          dimensions = {
            LoadBalancer = "app/orders-prod/0123456789abcdef"
          }
        }
      }
    }

    cpu_band = {
      description         = "CPU is outside its expected band. Compare with the deploy history."
      comparison_operator = "GreaterThanUpperThreshold"
      threshold_metric_id = "e1"
      evaluation_periods  = 3
      metric_queries = {
        e1 = {
          expression  = "ANOMALY_DETECTION_BAND(m1, 2)"
          label       = "CPU (expected)"
          return_data = true
        }
        m1 = {
          metric_name = "CPUUtilization"
          namespace   = "AWS/EC2"
          period      = 300
          stat        = "Average"
          return_data = true
          dimensions = {
            AutoScalingGroupName = "orders-prod-api"
          }
        }
      }
    }

    daily_orders = {
      description         = "Fewer than 100 orders today. Check the checkout flow."
      namespace           = "Orders"
      metric_name         = "OrdersPlaced"
      statistic           = "Sum"
      period              = 86400
      evaluation_periods  = 1
      comparison_operator = "LessThanThreshold"
      threshold           = 100
      wall_clock_window   = true
      wall_clock_timezone = "Europe/Berlin"
      alarm_actions       = ["arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
    }

    cpu_promql = {
      description            = "Average CPU is above 80 percent. Scale out or find the hot path."
      promql_query           = "avg(cpu_utilization_percent) > 80"
      evaluation_interval    = 60
      promql_pending_period  = 300
      promql_recovery_period = 120
    }
  }

  mute_rules = {
    weekly_maintenance = {
      alarm_keys  = ["queue_depth", "latency_p99"]
      expression  = "cron(0 2 * * SUN)"
      duration    = "PT2H"
      timezone    = "Europe/Berlin"
      description = "Weekly maintenance window."
      start_date  = "2030-01-06T00:00:00Z"
      expire_date = "2030-12-31T23:59:00Z"
    }

    migration = {
      alarm_keys = ["error_rate"]
      expression = "at(2030-06-15T22:00)"
      duration   = "PT4H"
    }
  }
}

output "alarm_arns" {
  description = "Alarm key to ARN."
  value       = module.alarms.alarm_arns
}

output "alarm_names" {
  description = "Alarm key to name."
  value       = module.alarms.alarm_names
}

output "mute_rule_arns" {
  description = "Mute rule key to ARN."
  value       = module.alarms.mute_rule_arns
}

output "mute_rule_names" {
  description = "Mute rule key to name."
  value       = module.alarms.mute_rule_names
}
