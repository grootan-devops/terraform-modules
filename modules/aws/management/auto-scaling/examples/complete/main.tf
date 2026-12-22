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
  region = "eu-west-1"
}

# An ECS service scaled on CPU, on requests per target and on queue backlog, with a step policy
# for bursts (invoked by the caller's alarm below) and two scheduled capacity changes. Pass the
# service ID and the ALB resource label by reference in a real stack; literals are used here so
# the example is self-contained.
module "auto_scaling" {
  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/management/auto-scaling?ref=<version>"

  application = "orders"
  environment = "prod"
  name        = "worker"

  tags = {
    Team = "payments"
  }

  target = {
    service_namespace  = "ecs"
    resource_id        = "service/orders-prod/worker"
    scalable_dimension = "ecs:service:DesiredCount"
    min_capacity       = 2
    max_capacity       = 20
    suspended_state = {
      dynamic_scaling_in_suspended = false
    }
  }

  policies = {
    cpu = {
      target_tracking_scaling_policy_configuration = {
        target_value       = 60
        scale_in_cooldown  = 300
        scale_out_cooldown = 60
        predefined_metric_specification = {
          predefined_metric_type = "ECSServiceAverageCPUUtilization"
        }
      }
    }

    requests = {
      target_tracking_scaling_policy_configuration = {
        target_value = 1000
        predefined_metric_specification = {
          predefined_metric_type = "ALBRequestCountPerTarget"
          resource_label         = "app/orders-prod/778d41231b141a0f/targetgroup/orders-worker/943f017f100becff"
        }
      }
    }

    backlog = {
      target_tracking_scaling_policy_configuration = {
        target_value     = 100
        disable_scale_in = true
        customized_metric_specification = {
          metric_name = "ApproximateNumberOfMessagesVisible"
          namespace   = "AWS/SQS"
          statistic   = "Average"
          dimensions = {
            QueueName = "orders-prod-jobs"
          }
        }
      }
    }

    burst = {
      policy_type = "StepScaling"
      step_scaling_policy_configuration = {
        adjustment_type         = "ChangeInCapacity"
        cooldown                = 60
        metric_aggregation_type = "Maximum"
        step_adjustments = [
          {
            scaling_adjustment          = 2
            metric_interval_lower_bound = 0
            metric_interval_upper_bound = 20
          },
          {
            scaling_adjustment          = 4
            metric_interval_lower_bound = 20
          },
        ]
      }
    }
  }

  scheduled_actions = {
    business-hours = {
      schedule     = "cron(0 7 ? * MON-FRI *)"
      timezone     = "Europe/Berlin"
      min_capacity = 4
      max_capacity = 20
    }

    night = {
      schedule     = "cron(0 20 ? * MON-FRI *)"
      timezone     = "Europe/Berlin"
      min_capacity = 2
    }
  }
}

# A step scaling policy acts only when a CloudWatch alarm invokes it. Application Auto Scaling
# creates and manages alarms for target tracking policies only; the caller owns the step alarm.
resource "aws_cloudwatch_metric_alarm" "burst" {
  alarm_name          = "orders-prod-worker-burst"
  alarm_description   = "Queue backlog above 500 for 2 minutes. Invokes the burst step scaling policy; if it keeps firing at max_capacity, raise max_capacity or check the consumers."
  namespace           = "AWS/SQS"
  metric_name         = "ApproximateNumberOfMessagesVisible"
  dimensions          = { QueueName = "orders-prod-jobs" }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 500
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [module.auto_scaling.policy_arns["burst"]]
}

output "target_id" {
  value = module.auto_scaling.target_id
}

output "policy_arns" {
  value = module.auto_scaling.policy_arns
}

output "policy_alarm_arns" {
  value = module.auto_scaling.policy_alarm_arns
}

output "scheduled_action_arns" {
  value = module.auto_scaling.scheduled_action_arns
}
