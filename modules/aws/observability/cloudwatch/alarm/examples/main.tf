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

module "kms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/security/kms?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "alerts"

  service_principals = {
    cloudwatch = {
      service         = "cloudwatch.amazonaws.com"
      actions         = ["kms:GenerateDataKey", "kms:Decrypt"]
      source_accounts = ["111122223333"]
    }
  }
}

module "alerts" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sns?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "alerts"
  kms_key_arn = module.kms.arn

  publishers = {
    alarms = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:*"
  }

  subscriptions = {
    chat = { endpoint_arn = "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-chat" }
  }
}

module "alarms" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/observability/cloudwatch/alarm?ref=<version>"

  application   = "orders"
  environment   = "prod"
  name          = "api"
  sns_topic_arn = module.alerts.arn

  tags = {
    Team = "payments"
  }

  alarms = {
    queue_depth = {
      description                        = "Messages are waiting in orders-prod-api. Check that the consumer is running and scaled."
      namespace                          = "AWS/SQS"
      metric_name                        = "ApproximateNumberOfMessagesVisible"
      dimensions                         = { QueueName = "orders-prod-api" }
      statistic                          = "Maximum"
      period                             = 60
      evaluation_periods                 = 5
      datapoints_to_alarm                = 3
      comparison_operator                = "GreaterThanOrEqualToThreshold"
      threshold                          = 1000
      treat_missing_data                 = "notBreaching"
      warm_up_period_duration_in_minutes = 15
    }

    latency_p99 = {
      description                           = "p99 latency is above 2 seconds. Check the slowest dependency in the trace view."
      namespace                             = "AWS/ApplicationELB"
      metric_name                           = "TargetResponseTime"
      dimensions                            = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
      extended_statistic                    = "p99"
      evaluate_low_sample_count_percentiles = "ignore"
      unit                                  = "Seconds"
      period                                = 300
      evaluation_periods                    = 3
      comparison_operator                   = "GreaterThanThreshold"
      threshold                             = 2
      alarm_actions                         = []
      ok_actions                            = []
    }

    error_rate = {
      description         = "The 5xx rate is above 5 percent. Check the target group health and the last deploy."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 5
      evaluation_periods  = 2
      alarm_actions       = []
      ok_actions          = []
      metric_queries = {
        rate = {
          expression  = "errors / requests * 100"
          label       = "5xx rate"
          return_data = true
        }
        requests = {
          namespace   = "AWS/ApplicationELB"
          metric_name = "RequestCount"
          dimensions  = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
          stat        = "Sum"
          period      = 300
          unit        = "Count"
        }
        errors = {
          namespace   = "AWS/ApplicationELB"
          metric_name = "HTTPCode_ELB_5XX_Count"
          dimensions  = { LoadBalancer = "app/orders-prod/0123456789abcdef" }
          stat        = "Sum"
          period      = 300
          unit        = "Count"
        }
      }
    }

    healthy_hosts = {
      description         = "No healthy target is left. Check the health check path and the last deploy."
      namespace           = "AWS/ApplicationELB"
      metric_name         = "HealthyHostCount"
      dimensions          = { LoadBalancer = "app/orders-prod/0123456789abcdef", TargetGroup = "targetgroup/orders-prod-api/0123456789abcdef" }
      statistic           = "Minimum"
      period              = 60
      evaluation_periods  = 3
      comparison_operator = "LessThanThreshold"
      threshold           = 1
      treat_missing_data  = "breaching"
      alarm_actions       = []
      ok_actions          = []
    }

    cpu_band = {
      description         = "CPU is above its usual band. Compare with the deploy history."
      comparison_operator = "GreaterThanUpperThreshold"
      threshold_metric_id = "band"
      evaluation_periods  = 3
      metric_queries = {
        band = {
          expression  = "ANOMALY_DETECTION_BAND(cpu, 2)"
          label       = "CPU (expected)"
          return_data = true
        }
        cpu = {
          namespace   = "AWS/EC2"
          metric_name = "CPUUtilization"
          dimensions  = { AutoScalingGroupName = "orders-prod-api" }
          stat        = "Average"
          period      = 300
          return_data = true
        }
      }
    }

    oldest_message = {
      description         = "A message in one of the queues is older than 15 minutes. Find the queue in the console."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 900
      evaluation_periods  = 3
      metric_queries = {
        oldest = {
          expression  = "SELECT MAX(ApproximateAgeOfOldestMessage) FROM SCHEMA(\"AWS/SQS\", QueueName)"
          label       = "Oldest message"
          period      = 60
          return_data = true
        }
      }
    }

    partner_errors = {
      description         = "The function of the partner account fails. Tell the partner team."
      comparison_operator = "GreaterThanThreshold"
      threshold           = 10
      evaluation_periods  = 1
      treat_missing_data  = "ignore"
      metric_queries = {
        errors = {
          account_id  = "444455556666"
          namespace   = "AWS/Lambda"
          metric_name = "Errors"
          dimensions  = { FunctionName = "partner-prod-import" }
          stat        = "Sum"
          period      = 300
          return_data = true
        }
      }
    }

    daily_orders = {
      description               = "Fewer than 100 orders today. Check the checkout flow."
      namespace                 = "Orders"
      metric_name               = "OrdersPlaced"
      statistic                 = "Sum"
      period                    = 86400
      evaluation_periods        = 1
      comparison_operator       = "LessThanThreshold"
      threshold                 = 100
      wall_clock_window         = true
      wall_clock_timezone       = "Europe/Berlin"
      alarm_actions             = [module.alerts.arn, "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
      ok_actions                = []
      insufficient_data_actions = [module.alerts.arn]
    }

    cpu_promql = {
      description            = "Average CPU is above 80 percent. Scale out or find the slow code."
      promql_query           = "avg(cpu_utilization_percent) > 80"
      evaluation_interval    = 60
      promql_pending_period  = 300
      promql_recovery_period = 120
    }

    new_api_errors = {
      description                                             = "On trial, sends no message yet. The new API answers with errors."
      namespace                                               = "AWS/ApiGateway"
      metric_name                                             = "5XXError"
      dimensions                                              = { ApiName = "orders-prod-v2" }
      statistic                                               = "Sum"
      period                                                  = 60
      evaluation_periods                                      = 5
      comparison_operator                                     = "GreaterThanThreshold"
      threshold                                               = 10
      actions_enabled                                         = false
      warm_up_period_duration_in_minutes                      = 60
      warm_up_only_start_evaluating_after_warm_up_period_ends = true
    }
  }

  log_alarms = {
    payment_errors = {
      description                        = "More than 10 failed payments in 5 minutes, twice in a row. The message has some of the log lines."
      log_group_arns                     = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-prod-payment"]
      kms_key_arns                       = ["arn:aws:kms:us-east-1:111122223333:key/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f"]
      query                              = "fields @timestamp, @message | filter level = \"ERROR\" and step = \"payment\""
      comparison_operator                = "GreaterThanThreshold"
      threshold                          = 10
      evaluation_periods                 = 3
      datapoints_to_alarm                = 2
      treat_missing_data                 = "notBreaching"
      log_lines                          = 5
      warm_up_period_duration_in_minutes = 15
    }

    slow_endpoints = {
      description         = "An endpoint needs more than 2 seconds on average. The message names the endpoint."
      log_group_arns      = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-prod-api", "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders-prod-payment"]
      query               = "filter ispresent(duration_ms)"
      aggregation         = "avg(duration_ms) by endpoint | sort desc"
      run_every_minutes   = 15
      window_minutes      = 30
      delay_seconds       = 180
      comparison_operator = "GreaterThanThreshold"
      threshold           = 2000
      alarm_actions       = [module.alerts.arn, "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
      ok_actions          = []
      tags_in_messages    = { only = ["Application", "Team"] }
    }
  }

  log_alarm_roles = {
    query_policy_arns        = ["arn:aws:iam::111122223333:policy/orders-prod-unmask-logs"]
    log_lines_policy_arns    = ["arn:aws:iam::111122223333:policy/orders-prod-more-rights"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  composite_alarms = {
    unhealthy = {
      description  = "Customers notice this: errors or slow answers, and no deploy is running. Follow the orders runbook."
      rule         = "(ALARM(error_rate) OR ALARM(latency_p99)) AND NOT ALARM(deploy)"
      other_alarms = { deploy = "orders-prod-deploy-running" }
      suppressor   = { alarm = "orders-prod-maintenance", wait_seconds = 60, extension_seconds = 300 }
    }

    outage = {
      description               = "At least two signals are bad at once. Call the person on duty."
      rule                      = "AT_LEAST(2, ALARM, (error_rate, latency_p99, healthy_hosts, payment_errors))"
      alarm_actions             = [module.alerts.arn, "arn:aws:lambda:us-east-1:111122223333:function:orders-prod-pager"]
      ok_actions                = [module.alerts.arn]
      insufficient_data_actions = [module.alerts.arn]
    }

    backlog = {
      description     = "On trial, sends no message yet. Messages wait although targets are healthy."
      rule            = "ALARM(queue_depth) AND OK(healthy_hosts)"
      actions_enabled = false
      suppressor      = { alarm = "cpu_band" }
    }
  }

  mute_rules = {
    weekly_maintenance = {
      alarm_keys  = ["queue_depth", "slow_endpoints", "unhealthy", "outage"]
      expression  = "cron(0 2 * * SUN)"
      duration    = "PT2H"
      timezone    = "Europe/Berlin"
      description = "Weekly maintenance window."
      start_date  = "2030-01-06T00:00:00Z"
      expire_date = "2030-12-31T23:59:00Z"
    }

    migration = {
      alarm_keys = ["oldest_message"]
      expression = "at(2030-06-15T22:00)"
      duration   = "PT4H"
    }
  }
}

output "alarm_arns" {
  description = "ARN of each alarm, by key."
  value       = module.alarms.alarm_arns
}
