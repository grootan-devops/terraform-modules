mock_provider "aws" {
  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mock"
    }
  }

  mock_resource "aws_cloudwatch_composite_alarm" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:composite"
    }
  }

  mock_resource "aws_cloudcontrolapi_resource" {
    defaults = {
      properties = "{\"Arn\":\"arn:aws:cloudwatch:us-east-1:111122223333:alarm:log\"}"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::111122223333:role/mock"
    }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_resource "aws_cloudwatch_alarm_mute_rule" {
    defaults = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm-mute-rule:mock"
    }
  }
}

variables {
  application = "orders"
  environment = "dev"
  name        = "api"

  simple_alarm = {
    description         = "Messages are waiting. Check the consumer."
    namespace           = "AWS/SQS"
    metric_name         = "ApproximateNumberOfMessagesVisible"
    statistic           = "Maximum"
    period              = 300
    evaluation_periods  = 1
    comparison_operator = "GreaterThanOrEqualToThreshold"
    threshold           = 1
    dimensions = {
      QueueName = "orders-dev-api"
    }
  }

  math_alarm = {
    description         = "5xx rate is above 5 percent. Check the targets."
    comparison_operator = "GreaterThanThreshold"
    threshold           = 5
    evaluation_periods  = 2
    metric_queries = {
      e1 = {
        expression  = "m2/m1*100"
        label       = "Error rate"
        return_data = true
      }
      m1 = {
        metric_name = "RequestCount"
        namespace   = "AWS/ApplicationELB"
        period      = 60
        stat        = "Sum"
        unit        = "Count"
        dimensions = {
          LoadBalancer = "app/web"
        }
      }
      m2 = {
        metric_name = "HTTPCode_ELB_5XX_Count"
        namespace   = "AWS/ApplicationELB"
        period      = 60
        stat        = "Sum"
        dimensions = {
          LoadBalancer = "app/web"
        }
      }
    }
  }

  anomaly_alarm = {
    description         = "CPU is outside its expected band. Check recent deploys."
    comparison_operator = "GreaterThanUpperThreshold"
    threshold_metric_id = "e1"
    evaluation_periods  = 2
    metric_queries = {
      e1 = {
        expression  = "ANOMALY_DETECTION_BAND(m1)"
        return_data = true
      }
      m1 = {
        metric_name = "CPUUtilization"
        namespace   = "AWS/EC2"
        period      = 120
        stat        = "Average"
        return_data = true
      }
    }
  }

  promql_alarm = {
    description            = "CPU above 80 percent. Scale out."
    promql_query           = "avg(cpu_utilization_percent) > 80"
    evaluation_interval    = 30
    promql_pending_period  = 300
    promql_recovery_period = 120
  }

  log_alarm = {
    description         = "Errors in the log. Search it with the query of the alarm."
    log_group_arns      = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders"]
    query               = "filter @message like /ERROR/"
    comparison_operator = "GreaterThanThreshold"
    threshold           = 10
  }

  mute_rule = {
    alarm_keys = ["queue_depth"]
    expression = "cron(0 2 * * *)"
    duration   = "PT4H"
  }

  topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts"
}

run "empty_inputs_create_nothing" {
  command = plan

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 0 && length(aws_cloudwatch_alarm_mute_rule.this) == 0
    error_message = "Empty alarms and mute_rules must create no resources."
  }

  assert {
    condition     = length(output.alarm_arns) == 0 && length(output.alarm_names) == 0 && length(aws_cloudwatch_composite_alarm.this) == 0
    error_message = "All four outputs must be empty maps."
  }
}

run "alarm_name_is_rendered_name_and_key" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_name == "orders-dev-api-queue_depth"
    error_message = "Alarm name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition     = output.alarm_names["queue_depth"] == "orders-dev-api-queue_depth"
    error_message = "alarm_names output must map the key to the alarm name."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_description == var.simple_alarm.description
    error_message = "description must map to alarm_description."
  }
}

run "default_actions_from_topic" {
  command = plan

  variables {
    sns_topic_arn = var.topic_arn
    alarms = {
      queue_depth = var.simple_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_actions == toset([var.topic_arn])
    error_message = "alarm_actions must be [sns_topic_arn]."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].ok_actions == toset([var.topic_arn])
    error_message = "ok_actions must be [sns_topic_arn]."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["queue_depth"].insufficient_data_actions) == 0
    error_message = "insufficient_data_actions must be empty by default."
  }
}

run "no_actions_without_topic" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_actions) == 0 && length(aws_cloudwatch_metric_alarm.this["queue_depth"].ok_actions) == 0
    error_message = "A null sns_topic_arn must give empty alarm and OK actions."
  }
}

run "per_alarm_action_override" {
  command = plan

  variables {
    sns_topic_arn = var.topic_arn
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        alarm_actions             = ["arn:aws:lambda:us-east-1:111122223333:function:pager"]
        ok_actions                = []
        insufficient_data_actions = ["arn:aws:sns:us-east-1:111122223333:data-gaps"]
      })
      default_actions = var.simple_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_actions == toset(["arn:aws:lambda:us-east-1:111122223333:function:pager"])
    error_message = "A set alarm_actions must replace the default."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["queue_depth"].ok_actions) == 0
    error_message = "An empty ok_actions must replace the default."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].insufficient_data_actions == toset(["arn:aws:sns:us-east-1:111122223333:data-gaps"])
    error_message = "A set insufficient_data_actions must be used."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["default_actions"].alarm_actions == toset([var.topic_arn])
    error_message = "An alarm without overrides keeps the default actions."
  }
}

run "governance_tags_win" {
  command = plan

  variables {
    tags = {
      Application = "caller"
      Environment = "caller"
      Name        = "caller"
      ManagedBy   = "caller"
      Team        = "core"
    }
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = var.mute_rule
    }
  }

  assert {
    condition = aws_cloudwatch_metric_alarm.this["queue_depth"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-api-queue_depth"
      ManagedBy   = "Terraform"
      Team        = "core"
    })
    error_message = "Alarm tags: governance tags must win, caller tags must be kept, Name must be the alarm name."
  }

  assert {
    condition = aws_cloudwatch_alarm_mute_rule.this["nightly"].tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-api-nightly"
      ManagedBy   = "Terraform"
      Team        = "core"
    })
    error_message = "Mute rule tags: governance tags must win, caller tags must be kept, Name must be the rule name."
  }
}

run "alarm_defaults" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].treat_missing_data == "missing"
    error_message = "treat_missing_data must default to missing."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].actions_enabled == true
    error_message = "actions_enabled must default to true."
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["queue_depth"].evaluation_criteria) == 0 && length(aws_cloudwatch_metric_alarm.this["queue_depth"].evaluation_window) == 0 && length(aws_cloudwatch_metric_alarm.this["queue_depth"].warm_up_configuration) == 0 && length(aws_cloudwatch_metric_alarm.this["queue_depth"].metric_query) == 0
    error_message = "A simple alarm must render no optional blocks."
  }
}

run "environment_is_a_label" {
  command = plan

  variables {
    environment = "prod"
    alarms = {
      queue_depth = var.simple_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_name == "orders-prod-api-queue_depth" && aws_cloudwatch_metric_alarm.this["queue_depth"].tags["Environment"] == "prod"
    error_message = "environment must change only names and labels."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].treat_missing_data == "missing" && aws_cloudwatch_metric_alarm.this["queue_depth"].actions_enabled == true && length(aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_actions) == 0
    error_message = "prod must use the same defaults as dev."
  }
}

run "metric_queries_render_blocks" {
  command = plan

  variables {
    alarms = {
      errors = var.math_alarm
      insights = {
        description         = "A DB instance is overloaded. Check RDS load."
        comparison_operator = "GreaterThanThreshold"
        threshold           = 0.6
        evaluation_periods  = 1
        treat_missing_data  = "notBreaching"
        metric_queries = {
          q1 = {
            expression  = "SELECT MAX(DBLoadRelativeToNumVCPUs) FROM SCHEMA(\"AWS/RDS\", DBInstanceIdentifier)"
            period      = 300
            return_data = true
          }
        }
      }
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["errors"].metric_query) == 3
    error_message = "Each metric_queries entry must render a metric_query block."
  }

  assert {
    condition     = length([for query in aws_cloudwatch_metric_alarm.this["errors"].metric_query : query if length(query.metric) == 1]) == 2
    error_message = "Only queries with metric_name may render a metric block."
  }

  assert {
    condition     = one([for query in aws_cloudwatch_metric_alarm.this["errors"].metric_query : length(query.metric) if query.id == "e1"]) == 0
    error_message = "An expression query must not render a metric block."
  }

  assert {
    condition     = one([for query in aws_cloudwatch_metric_alarm.this["errors"].metric_query : query.metric[0].period if query.id == "m1"]) == 60 && one([for query in aws_cloudwatch_metric_alarm.this["errors"].metric_query : query.period if query.id == "m1"]) == null
    error_message = "A metric query's period must be metric.period, not metric_query.period."
  }

  assert {
    condition     = one([for query in aws_cloudwatch_metric_alarm.this["errors"].metric_query : query.metric[0].dimensions["LoadBalancer"] if query.id == "m1"]) == "app/web"
    error_message = "Query dimensions must reach the metric block."
  }

  assert {
    condition     = one([for query in aws_cloudwatch_metric_alarm.this["insights"].metric_query : query.period if query.id == "q1"]) == 300
    error_message = "An expression query's period must be metric_query.period."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["errors"].metric_name == null && aws_cloudwatch_metric_alarm.this["errors"].namespace == null && aws_cloudwatch_metric_alarm.this["errors"].period == null
    error_message = "A metric_queries alarm must not set top-level metric fields."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["insights"].treat_missing_data == "notBreaching"
    error_message = "A set treat_missing_data must be used."
  }
}

run "anomaly_detection_alarm" {
  command = plan

  variables {
    alarms = {
      cpu_band = var.anomaly_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["cpu_band"].threshold_metric_id == "e1" && aws_cloudwatch_metric_alarm.this["cpu_band"].threshold == null
    error_message = "An anomaly alarm must set threshold_metric_id and no threshold."
  }
}

run "promql_alarm_renders_evaluation_criteria" {
  command = plan

  variables {
    alarms = {
      cpu_promql = var.promql_alarm
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["cpu_promql"].evaluation_criteria[0].promql_criteria[0].query == var.promql_alarm.promql_query
    error_message = "promql_query must map to evaluation_criteria.promql_criteria.query."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["cpu_promql"].evaluation_criteria[0].promql_criteria[0].pending_period == 300 && aws_cloudwatch_metric_alarm.this["cpu_promql"].evaluation_criteria[0].promql_criteria[0].recovery_period == 120
    error_message = "Pending and recovery periods must map to promql_criteria."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["cpu_promql"].evaluation_interval == 30
    error_message = "evaluation_interval must be set."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["cpu_promql"].comparison_operator == null && aws_cloudwatch_metric_alarm.this["cpu_promql"].evaluation_periods == null
    error_message = "A PromQL alarm must not set metric-alarm fields."
  }
}

run "wall_clock_alarm_renders_evaluation_window" {
  command = plan

  variables {
    alarms = {
      hourly = merge(var.simple_alarm, {
        period              = 3600
        wall_clock_window   = true
        wall_clock_timezone = "Europe/Berlin"
      })
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["hourly"].evaluation_window) == 1
    error_message = "wall_clock_window must render evaluation_window."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["hourly"].evaluation_window[0].wall_clock_window[0].timezone == "Europe/Berlin"
    error_message = "wall_clock_timezone must map to wall_clock_window.timezone."
  }
}

run "wall_clock_on_metric_queries" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        wall_clock_window = true
      })
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["errors"].evaluation_window) == 1
    error_message = "A metric_queries alarm whose query periods are supported may use wall_clock_window."
  }
}

run "warm_up_alarm_renders_configuration" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        warm_up_period_duration_in_minutes                      = 30
        warm_up_only_start_evaluating_after_warm_up_period_ends = true
      })
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].warm_up_configuration[0].warm_up_period_duration_in_minutes == 30
    error_message = "warm_up_period_duration_in_minutes must map to warm_up_configuration."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].warm_up_configuration[0].only_start_evaluating_after_warm_up_period_ends == true
    error_message = "The warm-up flag must map to only_start_evaluating_after_warm_up_period_ends."
  }
}

run "extended_statistic_forms" {
  command = plan

  variables {
    alarms = {
      p999 = merge(var.simple_alarm, {
        statistic                             = null
        extended_statistic                    = "p99.9"
        evaluate_low_sample_count_percentiles = "ignore"
      })
      tm90 = merge(var.simple_alarm, {
        statistic          = null
        extended_statistic = "tm90"
      })
      iqm = merge(var.simple_alarm, {
        statistic          = null
        extended_statistic = "IQM"
      })
      pr = merge(var.simple_alarm, {
        statistic          = null
        extended_statistic = "PR(10:90)"
      })
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["p999"].extended_statistic == "p99.9" && aws_cloudwatch_metric_alarm.this["p999"].statistic == null
    error_message = "extended_statistic must be passed through."
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["p999"].evaluate_low_sample_count_percentiles == "ignore"
    error_message = "evaluate_low_sample_count_percentiles must be passed through."
  }
}

run "mute_rule_targets_alarms_of_this_call" {
  command = plan

  variables {
    alarms = {
      zeta        = var.simple_alarm
      alpha       = var.simple_alarm
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      maintenance = {
        alarm_keys  = ["zeta", "alpha"]
        expression  = "cron(0 2 * * SUN)"
        duration    = "PT4H"
        timezone    = "Asia/Tokyo"
        description = "Weekly maintenance window."
        start_date  = "2026-01-01T00:00:00Z"
        expire_date = "2026-12-31T23:59:00Z"
      }
      one_off = {
        alarm_keys = ["queue_depth"]
        expression = "at(2026-12-31T23:59)"
        duration   = "P1DT12H"
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["maintenance"].mute_targets[0].alarm_names == toset(["orders-dev-api-alpha", "orders-dev-api-zeta"])
    error_message = "Mute targets must be the alarm names of alarm_keys."
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["maintenance"].name == "orders-dev-api-maintenance"
    error_message = "Mute rule name must be <application>-<environment>-<name>-<key>."
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["maintenance"].rule[0].schedule[0].expression == "cron(0 2 * * SUN)" && aws_cloudwatch_alarm_mute_rule.this["maintenance"].rule[0].schedule[0].duration == "PT4H" && aws_cloudwatch_alarm_mute_rule.this["maintenance"].rule[0].schedule[0].timezone == "Asia/Tokyo"
    error_message = "Schedule fields must map to rule.schedule."
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["maintenance"].start_date == "2026-01-01T00:00:00Z" && aws_cloudwatch_alarm_mute_rule.this["maintenance"].expire_date == "2026-12-31T23:59:00Z" && aws_cloudwatch_alarm_mute_rule.this["maintenance"].description == "Weekly maintenance window."
    error_message = "description, start_date and expire_date must be passed through."
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["one_off"].mute_targets[0].alarm_names == toset(["orders-dev-api-queue_depth"])
    error_message = "An at() rule must target its alarms."
  }
}

run "aiops_allowed_in_alarm_actions" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        alarm_actions = ["arn:aws:aiops:us-east-1:111122223333:investigation-group/0123456789abcdef"]
      })
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["queue_depth"].alarm_actions == toset(["arn:aws:aiops:us-east-1:111122223333:investigation-group/0123456789abcdef"])
    error_message = "An aiops ARN must be accepted in alarm_actions."
  }
}

run "apply_outputs_match_input_keys" {
  command = apply

  variables {
    sns_topic_arn = var.topic_arn
    alarms = {
      queue_depth = var.simple_alarm
      cpu_promql  = var.promql_alarm
    }
    mute_rules = {
      nightly = var.mute_rule
    }
  }

  override_resource {
    target = aws_cloudwatch_metric_alarm.this["queue_depth"]
    values = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-api-queue_depth"
    }
  }

  override_resource {
    target = aws_cloudwatch_metric_alarm.this["cpu_promql"]
    values = {
      arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-api-cpu_promql"
    }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["queue_depth", "cpu_promql"]) && toset(keys(output.alarm_names)) == toset(["queue_depth", "cpu_promql"])
    error_message = "Alarm output keys must equal the alarms keys."
  }

  assert {
    condition     = output.alarm_arns["queue_depth"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-api-queue_depth" && output.alarm_arns["cpu_promql"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:orders-dev-api-cpu_promql"
    error_message = "alarm_arns must map each key to its alarm ARN."
  }

  assert {
    condition     = keys(aws_cloudwatch_alarm_mute_rule.this) == ["nightly"] && aws_cloudwatch_alarm_mute_rule.this["nightly"].name == "orders-dev-api-nightly"
    error_message = "Mute rule output keys must equal the mute_rules keys."
  }
}

run "environment_qa_fails" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "empty_application_fails" {
  command = plan

  variables {
    application = " "
  }

  expect_failures = [var.application]
}

run "empty_name_fails" {
  command = plan

  variables {
    name = ""
  }

  expect_failures = [var.name]
}

run "alarm_key_pattern_fails" {
  command = plan

  variables {
    alarms = {
      QueueDepth = var.simple_alarm
    }
  }

  expect_failures = [var.alarms]
}

run "alarm_key_too_long_fails" {
  command = plan

  variables {
    alarms = {
      (join("", [for index in range(129) : "k"])) = var.simple_alarm
    }
  }

  expect_failures = [var.alarms]
}

run "keys_with_hyphens" {
  command = plan

  variables {
    alarms = {
      dc-ipv6_loss                                = var.simple_alarm
      (join("", [for index in range(128) : "k"])) = var.simple_alarm
    }
    mute_rules = { weekly-window = merge(var.mute_rule, { alarm_keys = ["dc-ipv6_loss"] }) }
    composite_alarms = {
      dc-health = {
        description  = "Look at the runbook."
        rule         = "ALARM(dc-ipv6_loss) AND NOT ALARM(in-deploy)"
        other_alarms = { in-deploy = "deploy-running" }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_metric_alarm.this["dc-ipv6_loss"].alarm_name == "${local.rendered_name}-dc-ipv6_loss"
    error_message = "An alarm key may have a hyphen."
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["weekly-window"].name == "${local.rendered_name}-weekly-window"
    error_message = "The key of a mute rule may have a hyphen."
  }

  assert {
    condition     = local.composite_rules["dc-health"] == "ALARM(\"${local.rendered_name}-dc-ipv6_loss\") AND NOT ALARM(\"deploy-running\")"
    error_message = "A rule must find keys with hyphens."
  }
}

run "alarm_rendered_name_too_long_fails" {
  command = plan

  variables {
    name = join("", [for index in range(250) : "n"])
    alarms = {
      a = var.simple_alarm
    }
  }

  expect_failures = [var.alarms]
}

run "mute_rule_rendered_name_too_long_fails" {
  command = plan

  variables {
    name = join("", [for index in range(200) : "n"])
    alarms = {
      a = var.simple_alarm
    }
    mute_rules = {
      (join("", ["m", join("", [for index in range(63) : "x"])])) = merge(var.mute_rule, {
        alarm_keys = ["a"]
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_key_pattern_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      Nightly = var.mute_rule
    }
  }

  expect_failures = [var.mute_rules]
}

run "no_mode_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = {
        description         = "No metric at all."
        comparison_operator = "GreaterThanThreshold"
        threshold           = 1
        evaluation_periods  = 1
      }
    }
  }

  expect_failures = [var.alarms]
}

run "metric_queries_with_metric_name_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_name = "RequestCount"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "promql_with_metric_name_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        metric_name = "CPUUtilization"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "statistic_with_extended_statistic_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        extended_statistic = "p99"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_statistic_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        statistic = "Median"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_extended_statistic_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        statistic          = null
        extended_statistic = "q99"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_comparison_operator_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        comparison_operator = "Bigger"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "anomaly_operator_without_threshold_metric_id_fails" {
  command = plan

  variables {
    alarms = {
      cpu_band = merge(var.anomaly_alarm, {
        threshold_metric_id = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "static_operator_without_threshold_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        threshold = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "threshold_metric_id_not_a_query_key_fails" {
  command = plan

  variables {
    alarms = {
      cpu_band = merge(var.anomaly_alarm, {
        threshold_metric_id = "band"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "empty_description_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        description = ""
      })
    }
  }

  expect_failures = [var.alarms]
}

run "description_over_1024_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        description = replace(format("%1025s", ""), " ", "d")
      })
    }
  }

  expect_failures = [var.alarms]
}

run "missing_evaluation_periods_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        evaluation_periods = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "datapoints_above_evaluation_periods_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        evaluation_periods  = 2
        datapoints_to_alarm = 3
      })
    }
  }

  expect_failures = [var.alarms]
}

run "period_45_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        period = 45
      })
    }
  }

  expect_failures = [var.alarms]
}

run "period_times_evaluation_periods_over_week_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        period             = 3600
        evaluation_periods = 169
      })
    }
  }

  expect_failures = [var.alarms]
}

run "short_period_over_one_day_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        period             = 60
        evaluation_periods = 1441
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_treat_missing_data_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        treat_missing_data = "zero"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "treat_missing_data_on_promql_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        treat_missing_data = "ignore"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "low_sample_percentiles_without_extended_statistic_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        evaluate_low_sample_count_percentiles = "ignore"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_unit_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        unit = "Furlongs"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_query_unit_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            unit = "count"
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "more_than_30_dimensions_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        dimensions = { for index in range(31) : "Dim${index}" => "value" }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_namespace_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        namespace = ":AWS/SQS"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "ten_metrics_and_ten_expressions" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(
          { for index in range(10) : "e${index}" => { expression = "SUM(METRICS())", return_data = index == 0 } },
          { for index in range(10) : "m${index}" => { metric_name = "RequestCount", namespace = "AWS/ApplicationELB", period = 60, stat = "Sum" } },
        )
      })
    }
  }

  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this["errors"].metric_query) == 20
    error_message = "AWS allows 10 metrics and 10 expressions in one alarm."
  }
}

run "more_than_10_metrics_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(
          { e1 = { expression = "SUM(METRICS())", return_data = true } },
          { for index in range(11) : "m${index}" => { metric_name = "RequestCount", namespace = "AWS/ApplicationELB", period = 60, stat = "Sum" } },
        )
      })
    }
  }

  expect_failures = [var.alarms]
}

run "more_than_10_expressions_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(
          { for index in range(11) : "e${index}" => { expression = "SUM(METRICS())", return_data = index == 0 } },
          { m1 = { metric_name = "RequestCount", namespace = "AWS/ApplicationELB", period = 60, stat = "Sum" } },
        )
      })
    }
  }

  expect_failures = [var.alarms]
}

run "two_results_fail" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m1 = merge(var.math_alarm.metric_queries.m1, { return_data = true })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "band_without_result_fails" {
  command = plan

  variables {
    alarms = {
      cpu = merge(var.anomaly_alarm, {
        metric_queries = { for id, query in var.anomaly_alarm.metric_queries : id => merge(query, { return_data = false }) }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_query_id_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = {
          E1 = {
            expression  = "SUM(METRICS())"
            return_data = true
          }
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "query_with_metric_name_and_expression_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          e1 = {
            expression  = "m2/m1*100"
            metric_name = "RequestCount"
            namespace   = "AWS/ApplicationELB"
            period      = 60
            stat        = "Sum"
            return_data = true
          }
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "query_metric_without_stat_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            stat = null
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_query_period_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            period = 7
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "no_return_data_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          e1 = merge(var.math_alarm.metric_queries.e1, {
            return_data = false
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "promql_without_evaluation_interval_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        evaluation_interval = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_promql_pending_period_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        promql_pending_period = 86401
      })
    }
  }

  expect_failures = [var.alarms]
}

run "promql_with_wall_clock_window_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        wall_clock_window = true
      })
    }
  }

  expect_failures = [var.alarms]
}

run "evaluation_interval_on_non_promql_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        evaluation_interval = 60
      })
    }
  }

  expect_failures = [var.alarms]
}

run "wall_clock_with_period_120_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        period            = 120
        wall_clock_window = true
      })
    }
  }

  expect_failures = [var.alarms]
}

run "wall_clock_timezone_without_window_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        wall_clock_timezone = "Europe/Berlin"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "warm_up_0_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        warm_up_period_duration_in_minutes = 0
      })
    }
  }

  expect_failures = [var.alarms]
}

run "warm_up_2881_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        warm_up_period_duration_in_minutes = 2881
      })
    }
  }

  expect_failures = [var.alarms]
}

run "warm_up_flag_without_duration_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        warm_up_only_start_evaluating_after_warm_up_period_ends = true
      })
    }
  }

  expect_failures = [var.alarms]
}

run "more_than_5_actions_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        alarm_actions = [for index in range(6) : "arn:aws:sns:us-east-1:111122223333:alerts-${index}"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_action_arn_family_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        ok_actions = ["arn:aws:sqs:us-east-1:111122223333:orders"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "autoscaling_action_with_threshold_metric_id_fails" {
  command = plan

  variables {
    alarms = {
      cpu_band = merge(var.anomaly_alarm, {
        alarm_actions = ["arn:aws:autoscaling:us-east-1:111122223333:scalingPolicy:0e3d9a6f-1111-2222-3333-000000000000:autoScalingGroupName/web:policyName/scale-out"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "static_operator_with_threshold_metric_id_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        threshold_metric_id = "e1"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "metric_queries_with_dimensions_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        dimensions = {
          LoadBalancer = "app/web"
        }
      })
    }
  }

  expect_failures = [var.alarms]
}

run "metric_queries_period_times_evaluation_periods_over_week_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        evaluation_periods = 169
        metric_queries = merge(var.math_alarm.metric_queries, {
          m1 = merge(var.math_alarm.metric_queries.m1, {
            period = 3600
          })
          m2 = merge(var.math_alarm.metric_queries.m2, {
            period = 3600
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "simple_without_statistic_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        statistic = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "null_comparison_operator_outside_promql_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        comparison_operator = null
      })
    }
  }

  expect_failures = [var.alarms]
}

run "datapoints_below_1_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        datapoints_to_alarm = 0
      })
    }
  }

  expect_failures = [var.alarms]
}

run "namespace_over_255_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        namespace = replace(format("%256s", ""), " ", "n")
      })
    }
  }

  expect_failures = [var.alarms]
}

run "query_more_than_30_dimensions_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            dimensions = { for index in range(31) : "Dim${index}" => "value" }
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_query_stat_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            stat = "Median"
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_query_account_id_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        metric_queries = merge(var.math_alarm.metric_queries, {
          m2 = merge(var.math_alarm.metric_queries.m2, {
            account_id = "12345"
          })
        })
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_evaluation_interval_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        evaluation_interval = 45
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_promql_recovery_period_fails" {
  command = plan

  variables {
    alarms = {
      cpu_promql = merge(var.promql_alarm, {
        promql_recovery_period = -1
      })
    }
  }

  expect_failures = [var.alarms]
}

run "tag_key_with_aws_prefix_fails" {
  command = plan

  variables {
    tags = {
      "AWS:team" = "core"
    }
  }

  expect_failures = [var.tags]
}

run "metric_queries_with_unit_fails" {
  command = plan

  variables {
    alarms = {
      errors = merge(var.math_alarm, {
        unit = "Count"
      })
    }
  }

  expect_failures = [var.alarms]
}

run "ok_actions_with_aiops_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        ok_actions = ["arn:aws:aiops:us-east-1:111122223333:investigation-group/0123456789abcdef"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "insufficient_data_actions_with_aiops_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = merge(var.simple_alarm, {
        insufficient_data_actions = ["arn:aws:aiops:us-east-1:111122223333:investigation-group/0123456789abcdef"]
      })
    }
  }

  expect_failures = [var.alarms]
}

run "wall_clock_timezone_over_50_fails" {
  command = plan

  variables {
    alarms = {
      hourly = merge(var.simple_alarm, {
        period              = 3600
        wall_clock_window   = true
        wall_clock_timezone = replace(format("%51s", ""), " ", "z")
      })
    }
  }

  expect_failures = [var.alarms]
}

run "bad_sns_topic_arn_fails" {
  command = plan

  variables {
    sns_topic_arn = "arn:aws:sqs:us-east-1:111122223333:alerts"
  }

  expect_failures = [var.sns_topic_arn]
}

run "more_than_46_tags_fails" {
  command = plan

  variables {
    tags = { for index in range(47) : "Tag${index}" => "value" }
  }

  expect_failures = [var.tags]
}

run "mute_rule_unknown_alarm_key_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        alarm_keys = ["queue_depth", "missing_alarm"]
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_empty_alarm_keys_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        alarm_keys = []
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_more_than_100_alarm_keys_fails" {
  command = plan

  variables {
    alarms = { for index in range(101) : "alarm_${index}" => var.simple_alarm }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        alarm_keys = [for index in range(101) : "alarm_${index}"]
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_bad_expression_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        expression = "rate(1 day)"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_bad_duration_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        duration = "4h"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_duration_under_pt1m_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        duration = "PT0M"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_duration_over_p15d_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        duration = "P15DT1M"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_dates_with_at_expression_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      one_off = merge(var.mute_rule, {
        expression = "at(2026-12-31T23:59)"
        start_date = "2026-12-01T00:00:00Z"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_date_seconds_not_00_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        start_date = "2026-01-01T00:00:30Z"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_expire_before_start_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        start_date  = "2026-06-01T00:00:00Z"
        expire_date = "2026-01-01T00:00:00Z"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_description_over_1024_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        description = replace(format("%1025s", ""), " ", "d")
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_timezone_over_50_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        timezone = replace(format("%51s", ""), " ", "z")
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_expression_over_256_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        expression = "cron(${replace(format("%252s", ""), " ", "0")})"
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "mute_rule_empty_timezone_fails" {
  command = plan

  variables {
    alarms = {
      queue_depth = var.simple_alarm
    }
    mute_rules = {
      nightly = merge(var.mute_rule, {
        timezone = " "
      })
    }
  }

  expect_failures = [var.mute_rules]
}

run "composite_minimal" {
  command = apply

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    sns_topic_arn    = "arn:aws:sns:us-east-1:111122223333:alerts"
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu) AND NOT OK(errors)" } }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].alarm_name == "orders-dev-api-health" && aws_cloudwatch_composite_alarm.this["health"].alarm_description == "Look at the runbook." && aws_cloudwatch_composite_alarm.this["health"].alarm_rule == "ALARM(\"orders-dev-api-cpu\") AND NOT OK(\"orders-dev-api-errors\")"
    error_message = "Keys in the rule must become the names of the alarms."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].actions_enabled && aws_cloudwatch_composite_alarm.this["health"].alarm_actions == toset(["arn:aws:sns:us-east-1:111122223333:alerts"]) && aws_cloudwatch_composite_alarm.this["health"].ok_actions == toset(["arn:aws:sns:us-east-1:111122223333:alerts"]) && length(aws_cloudwatch_composite_alarm.this["health"].insufficient_data_actions) == 0 && length(aws_cloudwatch_composite_alarm.this["health"].actions_suppressor) == 0
    error_message = "The default actions must go to the topic."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].tags == tomap({ Application = "orders", Environment = "dev", Name = "orders-dev-api-health", ManagedBy = "Terraform" })
    error_message = "The governance tags must be set."
  }

  assert {
    condition     = output.alarm_arns["health"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:composite" && output.alarm_names["health"] == "orders-dev-api-health" && length(output.alarm_arns) == 3 && length(output.alarm_names) == 3
    error_message = "The outputs must hold both kinds of alarms."
  }
}

run "composite_every_field" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "AT_LEAST(2, ALARM, (cpu, errors, db)) OR TRUE", other_alarms = { db = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:db" }, actions_enabled = false, alarm_actions = ["arn:aws:sns:us-east-1:111122223333:alerts"], ok_actions = [], insufficient_data_actions = ["arn:aws:sns:us-east-1:111122223333:alerts"], suppressor = { alarm = "cpu", wait_seconds = 0, extension_seconds = 30 } } }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].alarm_rule == "AT_LEAST(2, ALARM, (\"orders-dev-api-cpu\", \"orders-dev-api-errors\", \"arn:aws:cloudwatch:us-east-1:111122223333:alarm:db\")) OR TRUE"
    error_message = "Alarms of other calls must be accepted in the rule."
  }

  assert {
    condition     = !aws_cloudwatch_composite_alarm.this["health"].actions_enabled && aws_cloudwatch_composite_alarm.this["health"].alarm_actions == toset(["arn:aws:sns:us-east-1:111122223333:alerts"]) && length(aws_cloudwatch_composite_alarm.this["health"].ok_actions) == 0 && aws_cloudwatch_composite_alarm.this["health"].insufficient_data_actions == toset(["arn:aws:sns:us-east-1:111122223333:alerts"])
    error_message = "Own actions must replace the default."
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].alarm == "orders-dev-api-cpu" && aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].wait_period == 0 && aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].extension_period == 30
    error_message = "The suppressor must take a key and its times."
  }
}

run "composite_suppressor_name" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", suppressor = { alarm = "deploy-running" } } }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].alarm == "deploy-running" && aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].wait_period == 60 && aws_cloudwatch_composite_alarm.this["health"].actions_suppressor[0].extension_period == 60
    error_message = "A suppressor from elsewhere must be accepted, with 60 seconds."
  }
}

run "composite_muted" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)" } }
    mute_rules       = { night = { alarm_keys = ["health", "cpu"], expression = "cron(0 2 * * *)", duration = "PT1H" } }
  }

  assert {
    condition     = aws_cloudwatch_alarm_mute_rule.this["night"].mute_targets[0].alarm_names == toset(["orders-dev-api-cpu", "orders-dev-api-health"])
    error_message = "A mute rule must cover both kinds of alarms."
  }
}

run "composite_bad_key_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { Health = { description = "Look at the runbook.", rule = "ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_same_key_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { cpu = { description = "Look at the runbook.", rule = "ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_null_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = null }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_empty_description_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = " ", rule = "ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_long_description_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = replace(format("%1025s", ""), " ", "d"), rule = "ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_description_at_limit" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = replace(format("%1024s", ""), " ", "d"), rule = "ALARM(cpu)" } }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["health"].alarm_description) == 1024
    error_message = "1,024 characters must be accepted."
  }
}

run "composite_name_too_long_fails" {
  command = plan

  variables {
    name             = replace(format("%238s", ""), " ", "n")
    alarms           = { a = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(a)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_name_at_limit" {
  command = plan

  variables {
    name             = replace(format("%237s", ""), " ", "n")
    alarms           = { a = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(a)" } }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this["health"].alarm_name) == 255
    error_message = "A long name must be accepted."
  }
}

run "composite_quoted_name_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(\"cpu\")" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_space_around_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = " ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_empty_rule_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_unknown_key_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(disk)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_lower_case_word_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu) and OK(errors)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_open_parenthesis_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "(ALARM(cpu)" } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_unused_other_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", other_alarms = { db = "x" } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_other_same_key_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", other_alarms = { cpu = "x" } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_other_quote_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(db)", other_alarms = { db = "a\"b" } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_six_actions_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", alarm_actions = [for i in range(6) : "arn:aws:sns:us-east-1:111122223333:alerts${i}"] } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_bad_action_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", ok_actions = ["arn:aws:sqs:us-east-1:111122223333:q"] } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_negative_wait_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", suppressor = { alarm = "cpu", wait_seconds = -1 } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_half_extension_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", suppressor = { alarm = "cpu", extension_seconds = 1.5 } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_empty_suppressor_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)", suppressor = { alarm = "" } } }
  }

  expect_failures = [var.composite_alarms]
}

run "composite_rule_too_long_fails" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = join(" OR ", [for i in range(260) : "ALARM(cpu)"]), other_alarms = {} } }
    name             = replace(format("%40s", ""), " ", "n")
  }

  expect_failures = [aws_cloudwatch_composite_alarm.this["health"]]
}

run "composite_on" {
  state_key = "composite"
  command   = apply

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = { health = { description = "Look at the runbook.", rule = "ALARM(cpu)" } }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 1
    error_message = "The composite alarm must exist."
  }
}

run "composite_off" {
  state_key = "composite"
  command   = apply

  variables {
    alarms = { cpu = var.simple_alarm, errors = var.simple_alarm }
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 0 && length(aws_cloudwatch_metric_alarm.this) == 2
    error_message = "The composite alarm must go away, and the others must stay."
  }
}

run "composite_null_input" {
  command = plan

  variables {
    alarms           = { cpu = var.simple_alarm, errors = var.simple_alarm }
    composite_alarms = null
  }

  assert {
    condition     = length(aws_cloudwatch_composite_alarm.this) == 0
    error_message = "Null must behave like not set."
  }
}

run "log_alarms_off_by_default" {
  command = plan

  assert {
    condition     = length(aws_cloudcontrolapi_resource.log_alarm) + length(module.log_query_role) + length(module.log_lines_role) + length(data.aws_region.current) + length(terraform_data.region) == 0
    error_message = "Without log_alarms there must be no alarm, no role and no lookup."
  }
}

run "log_alarm_defaults" {
  state_key = "log"
  command   = apply

  variables {
    sns_topic_arn = var.topic_arn
    log_alarms    = { errors = var.log_alarm }
  }

  assert {
    condition = aws_cloudcontrolapi_resource.log_alarm["errors"].type_name == "AWS::CloudWatch::LogAlarm" && jsondecode(aws_cloudcontrolapi_resource.log_alarm["errors"].desired_state) == {
      AlarmName               = "orders-dev-api-errors"
      AlarmDescription        = "Errors in the log. Search it with the query of the alarm."
      ActionsEnabled          = true
      AlarmActions            = [var.topic_arn]
      OKActions               = [var.topic_arn]
      InsufficientDataActions = []
      ComparisonOperator      = "GreaterThanThreshold"
      Threshold               = 10
      QueryResultsToEvaluate  = 1
      QueryResultsToAlarm     = 1
      TreatMissingData        = "missing"
      ActionLogLineCount      = 0
      Tags = [
        { Key = "Application", Value = "orders" },
        { Key = "Environment", Value = "dev" },
        { Key = "ManagedBy", Value = "Terraform" },
        { Key = "Name", Value = "orders-dev-api-errors" },
      ]
      ScheduledQueryConfiguration = {
        QueryString           = "filter @message like /ERROR/"
        AggregationExpression = "count(*)"
        LogGroupIdentifiers   = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders"]
        ScheduledQueryRoleARN = "arn:aws:iam::111122223333:role/mock"
        ScheduleConfiguration = { ScheduleExpression = "rate(5 minutes)", StartTimeOffset = 420, EndTimeOffset = 120 }
        Tags = [
          { Key = "Application", Value = "orders" },
          { Key = "Environment", Value = "dev" },
          { Key = "ManagedBy", Value = "Terraform" },
          { Key = "Name", Value = "orders-dev-api-errors" },
        ]
      }
    }
    error_message = "The log alarm must have exactly these settings."
  }

  assert {
    condition     = module.log_query_role[0].name == "orders-dev-api-log-alarm-query-us-east-1" && length(module.log_lines_role) == 0
    error_message = "One role for the searches, and none for log lines."
  }

  assert {
    condition = jsonencode(local.log_query_statements) == jsonencode([
      { Sid = "SearchLogs", Effect = "Allow", Action = ["logs:StartQuery", "logs:GetQueryResults"], Resource = ["arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders", "arn:aws:logs:us-east-1:111122223333:log-group:/aws/lambda/orders:*"] },
      { Sid = "ActionsWithoutResource", Effect = "Allow", Action = ["logs:StopQuery", "logs:DescribeLogGroups"], Resource = "*" },
    ])
    error_message = "The role may search only this log group."
  }

  assert {
    condition     = output.alarm_arns["errors"] == "arn:aws:cloudwatch:us-east-1:111122223333:alarm:log" && output.alarm_names["errors"] == "orders-dev-api-errors"
    error_message = "The outputs must have the log alarm."
  }
}

run "log_alarms_off_again" {
  state_key = "log"
  command   = apply

  variables {
    alarms     = { queue_depth = var.simple_alarm }
    log_alarms = null
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.log_alarm) + length(module.log_query_role) == 0 && length(output.alarm_arns) == 1
    error_message = "Null must remove the log alarm and its role, and keep the others."
  }
}

run "log_alarm_every_field" {
  command = apply

  variables {
    sns_topic_arn = var.topic_arn
    log_alarms = {
      every = {
        description                                             = "Slow answers. Look at the trace."
        log_group_arns                                          = ["arn:aws:logs:us-east-1:111122223333:log-group:one", "arn:aws:logs:eu-west-1:444455556666:log-group:two"]
        kms_key_arns                                            = ["arn:aws:kms:us-east-1:111122223333:key/11111111-2222-3333-4444-555555555555"]
        query                                                   = "filter ispresent(latency)"
        aggregation                                             = "max(latency)"
        run_every_minutes                                       = 1
        window_minutes                                          = 10
        delay_seconds                                           = 0
        comparison_operator                                     = "LessThanOrEqualToThreshold"
        threshold                                               = 0.5
        evaluation_periods                                      = 5
        datapoints_to_alarm                                     = 3
        treat_missing_data                                      = "notBreaching"
        actions_enabled                                         = false
        alarm_actions                                           = ["arn:aws:ssm:us-east-1:111122223333:opsitem:3"]
        ok_actions                                              = []
        insufficient_data_actions                               = [var.topic_arn]
        log_lines                                               = 50
        warm_up_period_duration_in_minutes                      = 30
        warm_up_only_start_evaluating_after_warm_up_period_ends = true
        tags_in_messages                                        = { only = ["Name", "Application"] }
      }
      plain = merge(var.log_alarm, { aggregation = "avg(latency) by host, zone | sort desc", tags_in_messages = { except = ["ManagedBy"] } })
      all   = merge(var.log_alarm, { tags_in_messages = {} })
    }
    log_alarm_roles = {
      query_policy_arns        = ["arn:aws:iam::111122223333:policy/unmask"]
      log_lines_policy_arns    = ["arn:aws:iam::111122223333:policy/lines"]
      permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    }
  }

  assert {
    condition = alltrue([
      for state in [jsondecode(aws_cloudcontrolapi_resource.log_alarm["every"].desired_state)] : alltrue([
        state.ScheduledQueryConfiguration.LogGroupIdentifiers == ["arn:aws:logs:us-east-1:111122223333:log-group:one", "arn:aws:logs:eu-west-1:444455556666:log-group:two"],
        state.ScheduledQueryConfiguration.AggregationExpression == "max(latency)",
        state.ScheduledQueryConfiguration.ScheduleConfiguration == { ScheduleExpression = "rate(1 minute)", StartTimeOffset = 600, EndTimeOffset = 0 },
        state.ComparisonOperator == "LessThanOrEqualToThreshold", state.Threshold == 0.5,
        state.QueryResultsToEvaluate == 5, state.QueryResultsToAlarm == 3,
        state.TreatMissingData == "notBreaching", state.ActionsEnabled == false,
        state.AlarmActions == ["arn:aws:ssm:us-east-1:111122223333:opsitem:3"], state.OKActions == [], state.InsufficientDataActions == [var.topic_arn],
        state.ActionLogLineCount == 50, state.ActionLogLineRoleArn == "arn:aws:iam::111122223333:role/mock",
        state.WarmUpConfiguration == { WarmUpPeriodDurationInMinutes = 30, OnlyStartEvaluatingAfterWarmUpPeriodEnds = true },
        state.ActionConfiguration == { AlarmTagsPropagation = { Enabled = true, IncludedTagKeys = ["Application", "Name"] } },
      ])
    ])
    error_message = "Every field must reach the alarm."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.log_alarm["plain"].desired_state).ActionConfiguration == { AlarmTagsPropagation = { Enabled = true, ExcludedTagKeys = ["ManagedBy"] } } && jsondecode(aws_cloudcontrolapi_resource.log_alarm["all"].desired_state).ActionConfiguration == { AlarmTagsPropagation = { Enabled = true } }
    error_message = "except must leave tags out, and an empty object must send all."
  }

  assert {
    condition     = jsonencode(local.log_query_statements[2]) == jsonencode({ Sid = "ReadEncryptedLogs", Effect = "Allow", Action = ["kms:Decrypt", "kms:DescribeKey"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-2222-3333-4444-555555555555"] })
    error_message = "The query role must be able to read with the key."
  }

  assert {
    condition     = jsonencode(local.log_lines_statements) == jsonencode([{ Sid = "ReadLogLines", Effect = "Allow", Action = ["logs:GetQueryResults"], Resource = ["arn:aws:logs:us-east-1:111122223333:log-group:one", "arn:aws:logs:us-east-1:111122223333:log-group:one:*", "arn:aws:logs:eu-west-1:444455556666:log-group:two", "arn:aws:logs:eu-west-1:444455556666:log-group:two:*"] }])
    error_message = "The role for log lines may read only the groups of alarms with log_lines."
  }

  assert {
    condition     = module.log_lines_role[0].name == "orders-dev-api-log-alarm-lines-us-east-1"
    error_message = "An alarm with log_lines needs its own role."
  }
}

run "log_alarm_own_roles" {
  command = apply

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_lines = 5 }) }
    log_alarm_roles = {
      query_role     = { arn = "arn:aws:iam::111122223333:role/own-query" }
      log_lines_role = { arn = "arn:aws:iam::111122223333:role/own-lines" }
    }
  }

  assert {
    condition     = length(module.log_query_role) + length(module.log_lines_role) == 0 && jsondecode(aws_cloudcontrolapi_resource.log_alarm["errors"].desired_state).ScheduledQueryConfiguration.ScheduledQueryRoleARN == "arn:aws:iam::111122223333:role/own-query" && jsondecode(aws_cloudcontrolapi_resource.log_alarm["errors"].desired_state).ActionLogLineRoleArn == "arn:aws:iam::111122223333:role/own-lines"
    error_message = "With own roles the module must make none."
  }

  assert {
    condition     = jsondecode(aws_cloudcontrolapi_resource.log_alarm["errors"].desired_state).AlarmActions == []
    error_message = "Without a topic there must be no action."
  }
}

run "log_alarm_limits" {
  command = plan

  variables {
    log_alarms = {
      low  = merge(var.log_alarm, { run_every_minutes = 1, window_minutes = 1, delay_seconds = 0, evaluation_periods = 1, warm_up_period_duration_in_minutes = 1 })
      high = merge(var.log_alarm, { run_every_minutes = 43200, delay_seconds = 0, evaluation_periods = 100, datapoints_to_alarm = 100, warm_up_period_duration_in_minutes = 2880, aggregation = "count(*) by a, b, c, d, e | sort asc", log_group_arns = [for i in range(50) : "arn:aws:logs:us-east-1:111122223333:log-group:g${i}"] })
      gov  = merge(var.log_alarm, { log_group_arns = ["arn:aws-us-gov:logs:us-gov-west-1:111122223333:log-group:g"] })
    }
  }

  assert {
    condition     = length(aws_cloudcontrolapi_resource.log_alarm) == 3
    error_message = "The lowest and highest values must be accepted."
  }
}

run "log_alarm_in_composite_and_mute_rule" {
  command = apply

  variables {
    alarms     = { queue_depth = var.simple_alarm }
    log_alarms = { errors = var.log_alarm }
    composite_alarms = {
      outage = { description = "Both are bad.", rule = "ALARM(queue_depth) AND ALARM(errors)", suppressor = { alarm = "errors" } }
    }
    mute_rules = { night = { alarm_keys = ["errors", "queue_depth", "outage"], expression = "cron(0 2 * * *)", duration = "PT1H" } }
  }

  assert {
    condition     = aws_cloudwatch_composite_alarm.this["outage"].alarm_rule == "ALARM(\"orders-dev-api-queue_depth\") AND ALARM(\"orders-dev-api-errors\")" && one(aws_cloudwatch_composite_alarm.this["outage"].actions_suppressor).alarm == "orders-dev-api-errors"
    error_message = "A composite alarm must find a log alarm by its key."
  }

  assert {
    condition     = one(aws_cloudwatch_alarm_mute_rule.this["night"].mute_targets).alarm_names == toset(["orders-dev-api-errors", "orders-dev-api-outage", "orders-dev-api-queue_depth"])
    error_message = "A mute rule must find a log alarm by its key."
  }
}

run "log_alarm_key_fails" {
  command = plan

  variables {
    log_alarms = { Errors = var.log_alarm }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_null_entry_fails" {
  command = plan

  variables {
    log_alarms = { errors = null }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_long_name_fails" {
  command = plan

  variables {
    log_alarms = { (join("", [for i in range(120) : "a"])) = var.log_alarm }
    name       = join("", [for i in range(130) : "n"])
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_empty_description_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { description = " " }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_group_with_star_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_group_arns = ["arn:aws:logs:us-east-1:111122223333:log-group:g:*"] }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_no_group_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_group_arns = [] }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_key_alias_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:alias/logs"] }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_empty_query_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { query = "" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_long_query_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { query = join("", [for i in range(1001) : "0123456789"]) }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_aggregation_function_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { aggregation = "pct(latency, 99)" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_aggregation_with_bin_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { aggregation = "count(*) by bin(5m)" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_six_groups_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { aggregation = "count(*) by a, b, c, d, e, f" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_run_every_zero_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { run_every_minutes = 0 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_run_every_too_long_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { run_every_minutes = 43201, window_minutes = 1 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_window_too_long_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { window_minutes = 43200 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_delay_negative_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { delay_seconds = -1 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_band_operator_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { comparison_operator = "GreaterThanUpperThreshold" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_no_threshold_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { threshold = null }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_periods_101_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { evaluation_periods = 101 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_datapoints_above_periods_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { evaluation_periods = 2, datapoints_to_alarm = 3 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_missing_data_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { treat_missing_data = "good" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_action_service_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { alarm_actions = ["arn:aws:ssm-incidents::111122223333:response-plan/x"] }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_opsitem_when_ok_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { ok_actions = ["arn:aws:ssm:us-east-1:111122223333:opsitem:3"] }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_log_lines_51_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_lines = 51 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_log_lines_with_by_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_lines = 5, aggregation = "count(*) by host" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_log_lines_with_unmask_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { log_lines = 5, query = "fields unmask(@message)" }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_warm_up_too_long_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { warm_up_period_duration_in_minutes = 2881 }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_warm_up_flag_alone_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { warm_up_only_start_evaluating_after_warm_up_period_ends = true }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_tags_only_and_except_fails" {
  command = plan

  variables {
    log_alarms = { errors = merge(var.log_alarm, { tags_in_messages = { only = ["a"], except = ["b"] } }) }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_key_used_twice_fails" {
  command = plan

  variables {
    alarms     = { errors = var.simple_alarm }
    log_alarms = { errors = var.log_alarm }
  }

  expect_failures = [var.log_alarms]
}

run "log_alarm_roles_role_arn_fails" {
  command = plan

  variables {
    log_alarm_roles = { query_role = { arn = "own" } }
  }

  expect_failures = [var.log_alarm_roles]
}

run "log_alarm_roles_policy_with_own_role_fails" {
  command = plan

  variables {
    log_alarm_roles = { query_role = { arn = "arn:aws:iam::111122223333:role/own" }, query_policy_arns = ["arn:aws:iam::111122223333:policy/x"] }
  }

  expect_failures = [var.log_alarm_roles]
}

run "log_alarm_roles_lines_policy_with_own_role_fails" {
  command = plan

  variables {
    log_alarm_roles = { log_lines_role = { arn = "arn:aws:iam::111122223333:role/own" }, log_lines_policy_arns = ["arn:aws:iam::111122223333:policy/x"] }
  }

  expect_failures = [var.log_alarm_roles]
}

run "log_alarm_roles_policy_arn_fails" {
  command = plan

  variables {
    log_alarm_roles = { permissions_boundary_arn = "boundary" }
  }

  expect_failures = [var.log_alarm_roles]
}

run "log_alarm_key_with_own_role_fails" {
  command = plan

  variables {
    log_alarms      = { errors = merge(var.log_alarm, { kms_key_arns = ["arn:aws:kms:us-east-1:111122223333:key/1"] }) }
    log_alarm_roles = { query_role = { arn = "arn:aws:iam::111122223333:role/own" } }
  }

  expect_failures = [var.log_alarm_roles]
}

run "composite_with_key_of_log_alarm_fails" {
  command = plan

  variables {
    log_alarms       = { errors = var.log_alarm }
    composite_alarms = { errors = { description = "Look at the runbook.", rule = "ALARM(other)", other_alarms = { other = "x" } } }
  }

  expect_failures = [var.composite_alarms]
}
