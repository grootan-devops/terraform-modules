mock_provider "aws" {}

variables {
  application = "orders"
  environment = "dev"
  name        = "worker"
  target = {
    service_namespace  = "ecs"
    resource_id        = "service/orders-dev/worker"
    scalable_dimension = "ecs:service:DesiredCount"
    min_capacity       = 1
    max_capacity       = 4
  }
}

# ---------------------------------------------------------------------------
# Baseline (standard 07)
# ---------------------------------------------------------------------------

run "defaults" {
  command = plan

  assert {
    condition     = output.name == "orders-dev-worker"
    error_message = "Rendered name must be <application>-<environment>-<name>."
  }

  assert {
    condition = aws_appautoscaling_target.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-worker"
      ManagedBy   = "Terraform"
    })
    error_message = "The target must carry exactly the four mandatory tags by default."
  }

  assert {
    condition     = aws_appautoscaling_target.this.service_namespace == "ecs" && aws_appautoscaling_target.this.resource_id == "service/orders-dev/worker" && aws_appautoscaling_target.this.scalable_dimension == "ecs:service:DesiredCount"
    error_message = "Target identity must come from var.target."
  }

  assert {
    condition     = aws_appautoscaling_target.this.min_capacity == 1 && aws_appautoscaling_target.this.max_capacity == 4
    error_message = "Target capacity must come from var.target."
  }

  assert {
    condition     = length(aws_appautoscaling_target.this.suspended_state) == 0
    error_message = "suspended_state must be omitted by default."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this) == 0 && length(aws_appautoscaling_scheduled_action.this) == 0
    error_message = "No policy or scheduled action is created by default."
  }
}

run "caller_tags" {
  command = plan

  variables {
    tags = {
      CostCentre = "cc-42"
      Team       = "payments"
    }
  }

  assert {
    condition     = aws_appautoscaling_target.this.tags["CostCentre"] == "cc-42" && aws_appautoscaling_target.this.tags["Team"] == "payments"
    error_message = "Caller tags must be kept on the target."
  }

  assert {
    condition     = length(aws_appautoscaling_target.this.tags) == 6
    error_message = "Target tags must be the caller tags plus the four mandatory tags."
  }
}

run "tag_precedence" {
  command = plan

  variables {
    tags = {
      Name        = "caller-name"
      ManagedBy   = "caller"
      Application = "caller-app"
      Environment = "caller-env"
    }
  }

  assert {
    condition = aws_appautoscaling_target.this.tags == tomap({
      Application = "orders"
      Environment = "dev"
      Name        = "orders-dev-worker"
      ManagedBy   = "Terraform"
    })
    error_message = "Mandatory tags must win over caller tags."
  }
}

run "environment_label_rejects_qa" {
  command = plan

  variables {
    environment = "qa"
  }

  expect_failures = [var.environment]
}

run "environment_label_dev" {
  command = plan

  variables {
    environment = "dev"
  }

  assert {
    condition     = output.name == "orders-dev-worker" && aws_appautoscaling_target.this.min_capacity == 1 && aws_appautoscaling_target.this.max_capacity == 4
    error_message = "dev plan must use only the caller's values."
  }
}

run "environment_label_prod" {
  command = plan

  variables {
    environment = "prod"
  }

  assert {
    condition     = output.name == "orders-prod-worker" && aws_appautoscaling_target.this.tags["Environment"] == "prod"
    error_message = "prod changes only the labels."
  }

  assert {
    condition     = aws_appautoscaling_target.this.min_capacity == 1 && aws_appautoscaling_target.this.max_capacity == 4 && length(aws_appautoscaling_target.this.suspended_state) == 0
    error_message = "prod must plan the same settings as dev; environment is a label only."
  }
}

run "long_name" {
  command = plan

  variables {
    application = "abcdefghijklmnopqrstuvwxyz012345"
    environment = "staging"
    name        = "abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz01"
    policies = {
      "kkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkkk" = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

# B6 kms_key: not applicable. None of the three resources supports encryption at rest, so the module
# has no kms_key_arn input (spec OQ-1). terraform test cannot assert that a variable is absent.

run "integration_contracts_role_arn_not_a_role" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 1
      max_capacity       = 4
      role_arn           = "arn:aws:iam::123456789012:user/scaler"
    }
  }

  expect_failures = [var.target]
}

run "alarms_are_aws_managed" {
  variables {
    policies = {
      cpu = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  override_resource {
    target = aws_appautoscaling_policy.this["cpu"]
    values = {
      alarm_arns = [
        "arn:aws:cloudwatch:eu-west-1:123456789012:alarm:TargetTracking-service/orders-dev/worker-AlarmHigh-1",
        "arn:aws:cloudwatch:eu-west-1:123456789012:alarm:TargetTracking-service/orders-dev/worker-AlarmLow-1",
      ]
    }
  }

  assert {
    condition = output.policy_alarm_arns["cpu"] == tolist([
      "arn:aws:cloudwatch:eu-west-1:123456789012:alarm:TargetTracking-service/orders-dev/worker-AlarmHigh-1",
      "arn:aws:cloudwatch:eu-west-1:123456789012:alarm:TargetTracking-service/orders-dev/worker-AlarmLow-1",
    ])
    error_message = "policy_alarm_arns must echo the alarms Application Auto Scaling reports for each policy."
  }

  assert {
    condition     = keys(output.policy_alarm_arns) == keys(output.policy_arns)
    error_message = "policy_alarm_arns must have one entry per policy."
  }
}

run "role_arn_reaches_target" {
  command = plan

  variables {
    target = {
      service_namespace  = "elasticmapreduce"
      resource_id        = "instancegroup/j-2EEZNYKUA1NTV/ig-1791Y4E1L8YI0"
      scalable_dimension = "elasticmapreduce:instancegroup:InstanceCount"
      min_capacity       = 1
      max_capacity       = 10
      role_arn           = "arn:aws:iam::123456789012:role/emr-autoscaling"
    }
  }

  assert {
    condition     = aws_appautoscaling_target.this.role_arn == "arn:aws:iam::123456789012:role/emr-autoscaling"
    error_message = "role_arn must reach the target when set."
  }
}

# ---------------------------------------------------------------------------
# Positive runs
# ---------------------------------------------------------------------------

run "target_only" {
  assert {
    condition     = output.policy_arns == {} && output.policy_alarm_arns == {} && output.scheduled_action_arns == {}
    error_message = "A bare target has no policies and no scheduled actions."
  }

  assert {
    condition     = output.id == output.target_id && output.arn != ""
    error_message = "id and target_id must be the target ID, and arn must be set."
  }
}

run "target_tracking" {
  variables {
    policies = {
      cpu = {
        target_tracking_scaling_policy_configuration = {
          target_value       = 60
          scale_in_cooldown  = 120
          scale_out_cooldown = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["cpu"].name == "orders-dev-worker-cpu" && aws_appautoscaling_policy.this["cpu"].policy_type == "TargetTrackingScaling"
    error_message = "Policy name must be <rendered_name>-<key>, and the default type TargetTrackingScaling."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["cpu"].resource_id == "service/orders-dev/worker" && aws_appautoscaling_policy.this["cpu"].scalable_dimension == "ecs:service:DesiredCount" && aws_appautoscaling_policy.this["cpu"].service_namespace == "ecs"
    error_message = "Policy must inherit the target identity."
  }

  assert {
    condition     = aws_appautoscaling_policy.this["cpu"].target_tracking_scaling_policy_configuration[0].target_value == 60 && aws_appautoscaling_policy.this["cpu"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].predefined_metric_type == "ECSServiceAverageCPUUtilization"
    error_message = "Target tracking configuration must be passed through."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this["cpu"].step_scaling_policy_configuration) == 0
    error_message = "A target tracking policy must not carry a step configuration."
  }

  assert {
    condition     = length(output.policy_arns) == 1 && output.policy_arns["cpu"] == aws_appautoscaling_policy.this["cpu"].arn
    error_message = "policy_arns must map each key to its policy ARN."
  }
}

run "alb_target_tracking" {
  command = plan

  variables {
    policies = {
      requests = {
        target_tracking_scaling_policy_configuration = {
          target_value = 1000
          predefined_metric_specification = {
            predefined_metric_type = "ALBRequestCountPerTarget"
            resource_label         = "app/orders-alb/778d41231b141a0f/targetgroup/orders-tg/943f017f100becff"
          }
        }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["requests"].target_tracking_scaling_policy_configuration[0].predefined_metric_specification[0].resource_label == "app/orders-alb/778d41231b141a0f/targetgroup/orders-tg/943f017f100becff"
    error_message = "resource_label must be passed through for ALBRequestCountPerTarget."
  }
}

run "customized_metrics_with_different_shapes" {
  command = plan

  variables {
    policies = {
      backlog = {
        target_tracking_scaling_policy_configuration = {
          target_value = 100
          customized_metric_specification = {
            metric_name = "ApproximateNumberOfMessagesVisible"
            namespace   = "AWS/SQS"
            statistic   = "Average"
            dimensions  = { QueueName = "orders-dev-jobs" }
          }
        }
      }
      per_task = {
        target_tracking_scaling_policy_configuration = {
          target_value = 10
          customized_metric_specification = {
            metrics = [
              {
                id    = "m1"
                label = "visible"
                metric_stat = {
                  stat = "Sum"
                  metric = {
                    metric_name = "ApproximateNumberOfMessagesVisible"
                    namespace   = "AWS/SQS"
                    dimensions  = { QueueName = "orders-dev-jobs" }
                  }
                }
                return_data = false
              },
              {
                id          = "e1"
                expression  = "m1 / 4"
                label       = "backlog per task"
                return_data = true
              },
            ]
          }
        }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["backlog"].target_tracking_scaling_policy_configuration[0].customized_metric_specification[0].namespace == "AWS/SQS"
    error_message = "A single-metric customized specification must be passed through."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this["per_task"].target_tracking_scaling_policy_configuration[0].customized_metric_specification[0].metrics) == 2
    error_message = "A metric-math customized specification must render every metrics entry."
  }
}

run "step_scaling" {
  command = plan

  variables {
    policies = {
      scale_out = {
        policy_type = "StepScaling"
        step_scaling_policy_configuration = {
          adjustment_type         = "ChangeInCapacity"
          cooldown                = 60
          metric_aggregation_type = "Maximum"
          step_adjustments = [
            {
              scaling_adjustment          = 1
              metric_interval_lower_bound = 0
              metric_interval_upper_bound = 10
            },
            {
              scaling_adjustment          = 2
              metric_interval_lower_bound = 10
            },
          ]
        }
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_policy.this["scale_out"].policy_type == "StepScaling" && aws_appautoscaling_policy.this["scale_out"].step_scaling_policy_configuration[0].adjustment_type == "ChangeInCapacity"
    error_message = "Step scaling configuration must be passed through."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this["scale_out"].step_scaling_policy_configuration[0].step_adjustment) == 2
    error_message = "Both step adjustments must be rendered."
  }

  assert {
    condition     = length(aws_appautoscaling_policy.this["scale_out"].target_tracking_scaling_policy_configuration) == 0
    error_message = "A step policy must not carry a target tracking configuration."
  }
}

run "scheduled_actions" {
  variables {
    scheduled_actions = {
      launch-day = {
        schedule     = "at(2027-03-01T08:00:00)"
        min_capacity = 4
        max_capacity = 8
      }
      business-hours = {
        schedule     = "cron(0 8 ? * MON-FRI *)"
        timezone     = "Europe/Berlin"
        start_time   = "2027-01-01T00:00:00Z"
        end_time     = "2027-12-31T00:00:00Z"
        min_capacity = 2
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["business-hours"].timezone == "Europe/Berlin" && aws_appautoscaling_scheduled_action.this["launch-day"].timezone == null
    error_message = "timezone must be set on the cron action only."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["launch-day"].name == "launch-day" && aws_appautoscaling_scheduled_action.this["launch-day"].resource_id == "service/orders-dev/worker"
    error_message = "Scheduled action name must be its key, and it must inherit the target identity."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["launch-day"].scalable_target_action[0].min_capacity == "4" && aws_appautoscaling_scheduled_action.this["launch-day"].scalable_target_action[0].max_capacity == "8"
    error_message = "Scheduled capacity must be passed through."
  }

  assert {
    condition     = aws_appautoscaling_scheduled_action.this["business-hours"].scalable_target_action[0].max_capacity == null
    error_message = "An unset scheduled max_capacity must stay unset."
  }

  assert {
    condition     = length(output.scheduled_action_arns) == 2
    error_message = "scheduled_action_arns must have one entry per action."
  }
}

run "suspended_state" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 1
      max_capacity       = 4
      suspended_state = {
        scheduled_scaling_suspended = true
      }
    }
  }

  assert {
    condition     = aws_appautoscaling_target.this.suspended_state[0].scheduled_scaling_suspended == true && aws_appautoscaling_target.this.suspended_state[0].dynamic_scaling_in_suspended == false && aws_appautoscaling_target.this.suspended_state[0].dynamic_scaling_out_suspended == false
    error_message = "Only the flag set by the caller must be suspended."
  }
}

# ---------------------------------------------------------------------------
# Negative runs: one or more per validation block (standard 08 section 8.9)
# ---------------------------------------------------------------------------

run "invalid_application" {
  command = plan

  variables {
    application = "Orders_App"
  }

  expect_failures = [var.application]
}

run "invalid_name" {
  command = plan

  variables {
    name = "-worker"
  }

  expect_failures = [var.name]
}

run "invalid_tags_too_many" {
  command = plan

  variables {
    tags = { for i in range(43) : "key${i}" => "value" }
  }

  expect_failures = [var.tags]
}

run "v1_bad_namespace" {
  command = plan

  variables {
    target = {
      service_namespace  = "autoscaling"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 1
      max_capacity       = 4
    }
  }

  expect_failures = [var.target]
}

run "v2_dimension_prefix_mismatch" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "dynamodb:table:ReadCapacityUnits"
      min_capacity       = 1
      max_capacity       = 4
    }
  }

  expect_failures = [var.target]
}

run "v3_empty_resource_id" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = ""
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 1
      max_capacity       = 4
    }
  }

  expect_failures = [var.target]
}

run "v4_negative_min_capacity" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = -1
      max_capacity       = 4
    }
  }

  expect_failures = [var.target]
}

run "v5_max_below_min" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 5
      max_capacity       = 2
    }
  }

  expect_failures = [var.target]
}

run "v6_role_arn_not_iam_role" {
  command = plan

  variables {
    target = {
      service_namespace  = "ecs"
      resource_id        = "service/orders-dev/worker"
      scalable_dimension = "ecs:service:DesiredCount"
      min_capacity       = 1
      max_capacity       = 4
      role_arn           = "arn:aws:sns:eu-west-1:123456789012:topic"
    }
  }

  expect_failures = [var.target]
}

run "v6a_elasticmapreduce_without_role_arn" {
  command = plan

  variables {
    target = {
      service_namespace  = "elasticmapreduce"
      resource_id        = "instancegroup/j-2EEZNYKUA1NTV/ig-1791Y4E1L8YI0"
      scalable_dimension = "elasticmapreduce:instancegroup:InstanceCount"
      min_capacity       = 1
      max_capacity       = 10
    }
  }

  expect_failures = [var.target]
}

run "v7_bad_policy_key" {
  command = plan

  variables {
    policies = {
      "cpu policy" = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v8_predictive_scaling_rejected" {
  command = plan

  variables {
    policies = {
      forecast = {
        policy_type = "PredictiveScaling"
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v8a_step_scaling_on_dynamodb" {
  command = plan

  variables {
    target = {
      service_namespace  = "dynamodb"
      resource_id        = "table/orders"
      scalable_dimension = "dynamodb:table:ReadCapacityUnits"
      min_capacity       = 5
      max_capacity       = 100
    }
    policies = {
      steps = {
        policy_type = "StepScaling"
        step_scaling_policy_configuration = {
          adjustment_type  = "ChangeInCapacity"
          step_adjustments = [{ scaling_adjustment = 5, metric_interval_lower_bound = 0 }]
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v9_two_configurations" {
  command = plan

  variables {
    policies = {
      both = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
        step_scaling_policy_configuration = {
          adjustment_type  = "ChangeInCapacity"
          step_adjustments = [{ scaling_adjustment = 1, metric_interval_lower_bound = 0 }]
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v9_no_configuration" {
  command = plan

  variables {
    policies = {
      empty = {}
    }
  }

  expect_failures = [var.policies]
}

run "v10_target_value_zero" {
  command = plan

  variables {
    policies = {
      cpu = {
        target_tracking_scaling_policy_configuration = {
          target_value = 0
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v11_alb_without_resource_label" {
  command = plan

  variables {
    policies = {
      requests = {
        target_tracking_scaling_policy_configuration = {
          target_value = 1000
          predefined_metric_specification = {
            predefined_metric_type = "ALBRequestCountPerTarget"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v11_resource_label_on_non_alb_type" {
  command = plan

  variables {
    policies = {
      cpu = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
            resource_label         = "app/orders-alb/778d41231b141a0f/targetgroup/orders-tg/943f017f100becff"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v11a_predefined_and_customized" {
  command = plan

  variables {
    policies = {
      cpu = {
        target_tracking_scaling_policy_configuration = {
          target_value = 60
          predefined_metric_specification = {
            predefined_metric_type = "ECSServiceAverageCPUUtilization"
          }
          customized_metric_specification = {
            metric_name = "CPUUtilization"
            namespace   = "AWS/ECS"
            statistic   = "Average"
          }
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v12_empty_step_adjustments" {
  command = plan

  variables {
    policies = {
      steps = {
        policy_type = "StepScaling"
        step_scaling_policy_configuration = {
          adjustment_type  = "ChangeInCapacity"
          step_adjustments = []
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v12_inverted_bounds" {
  command = plan

  variables {
    policies = {
      steps = {
        policy_type = "StepScaling"
        step_scaling_policy_configuration = {
          adjustment_type = "ChangeInCapacity"
          step_adjustments = [
            {
              scaling_adjustment          = 1
              metric_interval_lower_bound = 10
              metric_interval_upper_bound = 5
            },
          ]
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v12a_bad_adjustment_type" {
  command = plan

  variables {
    policies = {
      steps = {
        policy_type = "StepScaling"
        step_scaling_policy_configuration = {
          adjustment_type  = "ChangeInPercent"
          step_adjustments = [{ scaling_adjustment = 1, metric_interval_lower_bound = 0 }]
        }
      }
    }
  }

  expect_failures = [var.policies]
}

run "v13_bad_schedule_key" {
  command = plan

  variables {
    scheduled_actions = {
      "nightly scale" = {
        schedule     = "cron(0 22 * * ? *)"
        min_capacity = 1
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v14_bad_schedule_expression" {
  command = plan

  variables {
    scheduled_actions = {
      nightly = {
        schedule     = "0 22 * * ? *"
        min_capacity = 1
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v15_timezone_on_rate" {
  command = plan

  variables {
    scheduled_actions = {
      hourly = {
        schedule     = "rate(1 hour)"
        timezone     = "Europe/Berlin"
        min_capacity = 1
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v16_no_capacity" {
  command = plan

  variables {
    scheduled_actions = {
      nightly = {
        schedule = "cron(0 22 * * ? *)"
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v16_fractional_min_capacity" {
  command = plan

  variables {
    scheduled_actions = {
      nightly = {
        schedule     = "cron(0 22 * * ? *)"
        min_capacity = 1.5
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v16_fractional_max_capacity" {
  command = plan

  variables {
    scheduled_actions = {
      nightly = {
        schedule     = "cron(0 22 * * ? *)"
        min_capacity = 1
        max_capacity = 2.5
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}

run "v17_start_not_before_end" {
  command = plan

  variables {
    scheduled_actions = {
      window = {
        schedule     = "cron(0 8 * * ? *)"
        start_time   = "2027-06-01T00:00:00Z"
        end_time     = "2027-01-01T00:00:00Z"
        min_capacity = 2
      }
    }
  }

  expect_failures = [var.scheduled_actions]
}
