# Sandbox account only (standard 07, gate step 7). Creates real alarms and a mute rule.
# It sits outside tests/ top level, so a plain `terraform test` (and CI) never runs it.
# Run from the module directory with sandbox credentials: terraform test -test-directory=tests/sandbox
# The alarms have no actions and watch a queue that does not exist, so they never notify.

provider "aws" {}

variables {
  application = "itest"
  environment = "dev"
  name        = "cwalarm"
}

run "create_alarms_and_mute_rule" {
  command = apply

  variables {
    tags = {
      Suite = "integration"
    }
    alarms = {
      queue_depth = {
        description         = "Integration test alarm. No action needed."
        namespace           = "AWS/SQS"
        metric_name         = "ApproximateNumberOfMessagesVisible"
        statistic           = "Maximum"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        dimensions = {
          QueueName = "itest-dev-cwalarm-absent"
        }
      }
      # Spec section 8 item 2: the API accepts these extended statistic forms.
      p999 = {
        description         = "Integration test alarm (p99.9). No action needed."
        namespace           = "AWS/SQS"
        metric_name         = "ApproximateAgeOfOldestMessage"
        extended_statistic  = "p99.9"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanThreshold"
        threshold           = 600
      }
      tm90 = {
        description         = "Integration test alarm (tm90). No action needed."
        namespace           = "AWS/SQS"
        metric_name         = "ApproximateAgeOfOldestMessage"
        extended_statistic  = "tm90"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanThreshold"
        threshold           = 600
      }
      iqm = {
        description         = "Integration test alarm (IQM). No action needed."
        namespace           = "AWS/SQS"
        metric_name         = "ApproximateAgeOfOldestMessage"
        extended_statistic  = "IQM"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanThreshold"
        threshold           = 600
      }
    }
    mute_rules = {
      nightly = {
        alarm_keys = ["queue_depth"]
        expression = "cron(0 2 * * *)"
        duration   = "PT1H"
      }
    }
  }

  assert {
    condition     = can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:itest-dev-cwalarm-queue_depth$", output.alarm_arns["queue_depth"]))
    error_message = "The alarm ARN must name the rendered alarm."
  }

  assert {
    condition     = length(output.mute_rule_arns["nightly"]) > 0 && output.mute_rule_names["nightly"] == "itest-dev-cwalarm-nightly"
    error_message = "The mute rule must be created with the rendered name."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].tags_all["Suite"] == "integration"
    error_message = "Caller tags must reach the alarm."
  }
}

# Spec section 7 risk 7: PutMetricAlarm ignores Tags on update; the provider must still apply a tag change.
run "update_tags" {
  command = apply

  variables {
    tags = {
      Suite = "integration-updated"
    }
    alarms = {
      queue_depth = {
        description         = "Integration test alarm. No action needed."
        namespace           = "AWS/SQS"
        metric_name         = "ApproximateNumberOfMessagesVisible"
        statistic           = "Maximum"
        period              = 300
        evaluation_periods  = 1
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = 1
        dimensions = {
          QueueName = "itest-dev-cwalarm-absent"
        }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].tags_all["Suite"] == "integration-updated"
    error_message = "A tag change must reach the alarm."
  }
}
