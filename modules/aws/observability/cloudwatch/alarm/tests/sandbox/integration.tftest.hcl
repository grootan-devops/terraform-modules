provider "aws" {}

variables {
  application = "alarm-sbx"
  environment = "dev"
  name        = "test"
}

run "every_kind" {
  variables {
    alarms = {
      simple = {
        description                        = "Sandbox test."
        namespace                          = "AWS/SQS"
        metric_name                        = "ApproximateNumberOfMessagesVisible"
        dimensions                         = { QueueName = "does-not-exist" }
        statistic                          = "Maximum"
        period                             = 300
        evaluation_periods                 = 1
        comparison_operator                = "GreaterThanThreshold"
        threshold                          = 1
        warm_up_period_duration_in_minutes = 5
      }

      band = {
        description         = "Sandbox test."
        comparison_operator = "GreaterThanUpperThreshold"
        threshold_metric_id = "e1"
        evaluation_periods  = 2
        metric_queries = {
          e1 = { expression = "ANOMALY_DETECTION_BAND(m1, 2)", return_data = true }
          m1 = { metric_name = "CPUUtilization", namespace = "AWS/EC2", period = 300, stat = "Average", return_data = true }
        }
      }

      promql = {
        description         = "Sandbox test."
        promql_query        = "avg(cpu_utilization_percent) > 80"
        evaluation_interval = 60
      }
    }

    composite_alarms = {
      any = {
        description = "Sandbox test."
        rule        = "ALARM(simple) OR (ALARM(band) AND NOT OK(simple))"
        suppressor  = { alarm = "simple" }
      }
    }

    mute_rules = {
      once = {
        alarm_keys = ["simple", "any"]
        expression = "at(2035-01-01T00:00)"
        duration   = "PT1H"
      }
    }
  }

  assert {
    condition     = length([for arn in values(output.alarm_arns) : arn if can(regex(":cloudwatch:.*:alarm:alarm-sbx-dev-test-", arn))]) == 4
    error_message = "CloudWatch must accept each kind of alarm, the composite alarm and the mute rule."
  }
}
