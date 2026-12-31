variables {
  application = "shop"
  environment = "dev"
  name        = "nightly"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
}

mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }

  mock_data "aws_kms_key" {
    defaults = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_scheduler_schedule_group" {
    defaults = { id = "shop-dev-nightly", arn = "arn:aws:scheduler:us-east-1:111122223333:schedule-group/shop-dev-nightly" }
  }

  mock_resource "aws_scheduler_schedule" {
    defaults = { arn = "arn:aws:scheduler:us-east-1:111122223333:schedule/shop-dev-nightly/mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_scheduler_schedule_group.this.name == "shop-dev-nightly" && aws_scheduler_schedule_group.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-nightly", ManagedBy = "Terraform" }) && length(aws_scheduler_schedule.this) == 0 && length(module.role) == 0
    error_message = "Without schedules there is only the group."
  }

  assert {
    condition     = output.id == "shop-dev-nightly" && output.arn == "arn:aws:scheduler:us-east-1:111122223333:schedule-group/shop-dev-nightly" && length(output.schedule_arns) == 0 && output.role_arn == null && length(output.alarm_arns) == 0
    error_message = "The outputs must name the group."
  }
}

run "one_schedule" {
  command   = apply
  state_key = "one"

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].name == "shop-dev-nightly-job" && aws_scheduler_schedule.this["job"].group_name == "shop-dev-nightly" && aws_scheduler_schedule.this["job"].schedule_expression == "rate(5 minutes)" && aws_scheduler_schedule.this["job"].schedule_expression_timezone == "UTC" && aws_scheduler_schedule.this["job"].state == "ENABLED" && aws_scheduler_schedule.this["job"].action_after_completion == "NONE" && aws_scheduler_schedule.this["job"].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_scheduler_schedule.this["job"].start_date == null && aws_scheduler_schedule.this["job"].end_date == null && aws_scheduler_schedule.this["job"].description == null && aws_scheduler_schedule.this["job"].flexible_time_window[0].mode == "OFF" && aws_scheduler_schedule.this["job"].flexible_time_window[0].maximum_window_in_minutes == null
    error_message = "The schedule must be on, in UTC, exact, and encrypted with your key."
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].target[0].arn == "arn:aws:sqs:us-east-1:111122223333:jobs" && aws_scheduler_schedule.this["job"].target[0].role_arn == module.role[0].arn && aws_scheduler_schedule.this["job"].target[0].input == null && aws_scheduler_schedule.this["job"].target[0].retry_policy[0].maximum_event_age_in_seconds == 86400 && aws_scheduler_schedule.this["job"].target[0].retry_policy[0].maximum_retry_attempts == 185 && length(aws_scheduler_schedule.this["job"].target[0].dead_letter_config) == 0 && length(aws_scheduler_schedule.this["job"].target[0].sqs_parameters) == 0
    error_message = "The target must get the role and the retries of AWS."
  }

  assert {
    condition     = module.role[0].name == "shop-dev-nightly-scheduler-targets-us-east-1" && output.role_arn == module.role[0].arn && local.group_arn == "arn:aws:scheduler:us-east-1:111122223333:schedule-group/shop-dev-nightly"
    error_message = "The role trusts only this group."
  }

  assert {
    condition     = toset(keys(local.role_statements)) == toset(["Sqs", "ReadInputs"]) && jsonencode(local.role_statements.Sqs.actions) == jsonencode(["sqs:SendMessage"]) && jsonencode(local.role_statements.Sqs.resources) == jsonencode(["arn:aws:sqs:us-east-1:111122223333:jobs"]) && jsonencode(local.role_statements.ReadInputs.actions) == jsonencode(["kms:Decrypt"]) && jsonencode(local.role_statements.ReadInputs.resources) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]) && local.role_statements.ReadInputs.conditions[0].variable == "kms:EncryptionContext:aws:scheduler:schedule:arn" && jsonencode(local.role_statements.ReadInputs.conditions[0].values) == jsonencode(["arn:aws:scheduler:us-east-1:111122223333:schedule/shop-dev-nightly/*"])
    error_message = "The role may only send to this queue and read the inputs of this group."
  }

  assert {
    condition     = output.schedule_arns == tomap({ job = "arn:aws:scheduler:us-east-1:111122223333:schedule/shop-dev-nightly/mocked" })
    error_message = "The output must name the schedule."
  }
}

run "one_schedule_off" {
  command   = apply
  state_key = "one"

  assert {
    condition     = length(aws_scheduler_schedule.this) == 0 && length(module.role) == 0 && aws_scheduler_schedule_group.this.name == "shop-dev-nightly" && output.role_arn == null
    error_message = "The schedule and the role go, and the group stays."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    encryption               = null
    schedules                = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    alarms                   = null
  }

  assert {
    condition     = length(aws_scheduler_schedule.this) == 0 && length(data.aws_kms_key.this) == 1 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    alarms = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    schedules = {
      job = {
        expression              = "rate(1 day)"
        timezone                = null
        description             = null
        enabled                 = null
        start_date              = null
        end_date                = null
        flexible_window_minutes = null
        delete_after_completion = null
        retry                   = null
        dead_letter_queue       = null
        target                  = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", input = null, kms_key_arn = null, pass_role_arns = null, universal = null, sqs = null, kinesis = null, event = null, ecs = null, sagemaker = null }
      }
    }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression_timezone == "UTC" && aws_scheduler_schedule.this["job"].state == "ENABLED" && aws_scheduler_schedule.this["job"].action_after_completion == "NONE" && aws_scheduler_schedule.this["job"].flexible_time_window[0].mode == "OFF" && aws_scheduler_schedule.this["job"].target[0].retry_policy[0].maximum_retry_attempts == 185 && toset(keys(local.role_statements)) == toset(["Sqs", "ReadInputs"])
    error_message = "null fields must be the same as not set."
  }
}

run "settings" {
  command = apply

  variables {
    tags = { Team = "shop", Environment = "wrong" }
    schedules = {
      cron = {
        expression              = "cron(0 2 ? * MON-FRI *)"
        timezone                = "Europe/Berlin"
        description             = "Every working day."
        enabled                 = false
        start_date              = "2027-01-01T00:00:00Z"
        end_date                = "2027-12-31T00:00:00Z"
        flexible_window_minutes = 15
        delete_after_completion = true
        retry                   = { max_age_seconds = 60, max_attempts = 0 }
        dead_letter_queue       = { arn = "arn:aws:sqs:us-east-1:111122223333:failed", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
        target                  = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs.fifo", input = "work", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", sqs = { message_group_id = "night" } }
      }
      once = { expression = "at(2027-03-01T08:00:00)", delete_after_completion = true, target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } }
    }
  }

  assert {
    condition     = aws_scheduler_schedule.this["cron"].schedule_expression == "cron(0 2 ? * MON-FRI *)" && aws_scheduler_schedule.this["cron"].schedule_expression_timezone == "Europe/Berlin" && aws_scheduler_schedule.this["cron"].description == "Every working day." && aws_scheduler_schedule.this["cron"].state == "DISABLED" && aws_scheduler_schedule.this["cron"].start_date == "2027-01-01T00:00:00Z" && aws_scheduler_schedule.this["cron"].end_date == "2027-12-31T00:00:00Z" && aws_scheduler_schedule.this["cron"].flexible_time_window[0].mode == "FLEXIBLE" && aws_scheduler_schedule.this["cron"].flexible_time_window[0].maximum_window_in_minutes == 15 && aws_scheduler_schedule.this["cron"].action_after_completion == "DELETE"
    error_message = "Every time setting must reach the schedule."
  }

  assert {
    condition     = aws_scheduler_schedule.this["cron"].target[0].input == "work" && aws_scheduler_schedule.this["cron"].target[0].retry_policy[0].maximum_event_age_in_seconds == 60 && aws_scheduler_schedule.this["cron"].target[0].retry_policy[0].maximum_retry_attempts == 0 && aws_scheduler_schedule.this["cron"].target[0].dead_letter_config[0].arn == "arn:aws:sqs:us-east-1:111122223333:failed" && aws_scheduler_schedule.this["cron"].target[0].sqs_parameters[0].message_group_id == "night" && aws_scheduler_schedule.this["once"].action_after_completion == "DELETE"
    error_message = "Input, retry, queue and message group must reach the target."
  }

  assert {
    condition     = jsonencode(local.role_statements.SendToDeadLetterQueues.resources) == jsonencode(["arn:aws:sqs:us-east-1:111122223333:failed"]) && jsonencode(local.role_statements.SendToDeadLetterQueues.actions) == jsonencode(["sqs:SendMessage"]) && jsonencode(local.role_statements.UseMessageKeys.resources) == jsonencode(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]) && jsonencode(local.role_statements.UseMessageKeys.actions) == jsonencode(["kms:Decrypt", "kms:GenerateDataKey"]) && jsonencode(local.role_statements.UseMessageKeys.conditions[0].values) == jsonencode(["kinesis.*.amazonaws.com", "sns.*.amazonaws.com", "sqs.*.amazonaws.com"])
    error_message = "The role may use the dead-letter queue and the keys."
  }

  assert {
    condition     = aws_scheduler_schedule_group.this.tags == tomap({ Team = "shop", Application = "shop", Environment = "dev", Name = "shop-dev-nightly", ManagedBy = "Terraform" })
    error_message = "The governance tags must win."
  }
}

run "placeholders_inside_jsonencode" {
  command = apply

  variables {
    schedules = {
      job   = { expression = "rate(1 minute)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs.fifo", sqs = { message_group_id = "a" }, input = jsonencode({ planned = "<aws.scheduler.scheduled-time>", run = "<aws.scheduler.execution-id>", text = "a < b" }) } }
      plain = { expression = "rate(1 minute)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", input = "{\"planned\":\"<aws.scheduler.scheduled-time>\"}" } }
    }
  }

  assert {
    condition     = strcontains(aws_scheduler_schedule.this["job"].target[0].input, "\"planned\":\"<aws.scheduler.scheduled-time>\"") && strcontains(aws_scheduler_schedule.this["job"].target[0].input, "\"run\":\"<aws.scheduler.execution-id>\"") && strcontains(aws_scheduler_schedule.this["job"].target[0].input, "a \\u003c b") && aws_scheduler_schedule.this["plain"].target[0].input == "{\"planned\":\"<aws.scheduler.scheduled-time>\"}"
    error_message = "AWS must find its placeholders, and other text stays as it is."
  }
}

run "target_types" {
  command = apply

  variables {
    schedules = {
      function = { expression = "rate(1 hour)", target = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:report:live", input = jsonencode({ kind = "day" }) } }
      flow     = { expression = "rate(1 hour)", target = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:report" } }
      topic    = { expression = "rate(1 hour)", target = { type = "sns", arn = "arn:aws:sns:us-east-1:111122223333:report" } }
      stream   = { expression = "rate(1 hour)", target = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/report", kinesis = { partition_key = "day" } } }
      files    = { expression = "rate(1 hour)", target = { type = "firehose", arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/report" } }
      build    = { expression = "rate(1 hour)", target = { type = "codebuild", arn = "arn:aws:codebuild:us-east-1:111122223333:project/report" } }
      pipeline = { expression = "rate(1 hour)", target = { type = "codepipeline", arn = "arn:aws:codepipeline:us-east-1:111122223333:report" } }
      model    = { expression = "rate(1 hour)", target = { type = "sagemaker-pipeline", arn = "arn:aws:sagemaker:us-east-1:111122223333:pipeline/report", sagemaker = { parameters = { Kind = "day" } } } }
      event    = { expression = "rate(1 hour)", target = { type = "event-bus", arn = "arn:aws:events:us-east-1:111122223333:event-bus/default", event = { source = "shop.clock", detail_type = "Day started" }, input = "{}" } }
      stop     = { expression = "rate(1 hour)", target = { type = "universal", input = jsonencode({ DbInstanceIdentifier = "test" }), pass_role_arns = ["arn:aws:iam::111122223333:role/x"], universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = ["arn:aws:rds:us-east-1:111122223333:db:test"] } } }
    }
  }

  assert {
    condition     = jsonencode(local.role_statements.Lambda.actions) == jsonencode(["lambda:InvokeFunction"]) && jsonencode(local.role_statements.Lambda.resources) == jsonencode(["arn:aws:lambda:us-east-1:111122223333:function:report:live"]) && jsonencode(local.role_statements.StepFunctions.actions) == jsonencode(["states:StartExecution"]) && jsonencode(local.role_statements.Sns.actions) == jsonencode(["sns:Publish"]) && jsonencode(local.role_statements.Kinesis.actions) == jsonencode(["kinesis:PutRecord"]) && jsonencode(local.role_statements.Firehose.actions) == jsonencode(["firehose:PutRecord"]) && jsonencode(local.role_statements.Codebuild.actions) == jsonencode(["codebuild:StartBuild"]) && jsonencode(local.role_statements.Codepipeline.actions) == jsonencode(["codepipeline:StartPipelineExecution"]) && jsonencode(local.role_statements.SagemakerPipeline.actions) == jsonencode(["sagemaker:StartPipelineExecution"]) && jsonencode(local.role_statements.EventBus.actions) == jsonencode(["events:PutEvents"]) && jsonencode(local.role_statements.EventBus.resources) == jsonencode(["arn:aws:events:us-east-1:111122223333:event-bus/default"])
    error_message = "Each type has only its own action on its own target."
  }

  assert {
    condition     = aws_scheduler_schedule.this["stop"].target[0].arn == "arn:aws:scheduler:::aws-sdk:rds:stopDBInstance" && jsonencode(local.role_statements.CallApi7.actions) == jsonencode(["rds:StopDBInstance"]) && jsonencode(local.role_statements.CallApi7.resources) == jsonencode(["arn:aws:rds:us-east-1:111122223333:db:test"]) && jsonencode(local.role_statements.PassRole7.resources) == jsonencode(["arn:aws:iam::111122223333:role/x"]) && length(local.role_statements) == 12
    error_message = "A universal target has only the rights that you name."
  }

  assert {
    condition     = aws_scheduler_schedule.this["function"].target[0].input == "{\"kind\":\"day\"}" && aws_scheduler_schedule.this["stream"].target[0].kinesis_parameters[0].partition_key == "day" && aws_scheduler_schedule.this["event"].target[0].eventbridge_parameters[0].source == "shop.clock" && aws_scheduler_schedule.this["event"].target[0].eventbridge_parameters[0].detail_type == "Day started" && [for parameter in aws_scheduler_schedule.this["model"].target[0].sagemaker_pipeline_parameters[0].pipeline_parameter : [parameter.name, parameter.value]] == [["Kind", "day"]]
    error_message = "The settings must reach the target."
  }
}

run "ecs" {
  command = apply

  variables {
    schedules = {
      fargate = {
        expression = "rate(1 day)"
        target = {
          type           = "ecs"
          arn            = "arn:aws:ecs:us-east-1:111122223333:cluster/shop"
          pass_role_arns = ["arn:aws:iam::111122223333:role/execution", "arn:aws:iam::111122223333:role/task"]
          ecs = {
            task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders"
            task_count          = 10
            launch_type         = "FARGATE"
            platform_version    = "1.4.0"
            network             = { subnet_ids = ["subnet-1a"], security_group_ids = ["sg-1a"], assign_public_ip = true }
            group               = "orders"
            reference_id        = "clean"
            tags                = { Team = "orders" }
            propagate_tags      = true
            managed_tags        = true
            execute_command     = true
          }
        }
      }
      ec2 = {
        expression = "rate(1 day)"
        target = {
          type = "ecs"
          arn  = "arn:aws:ecs:us-east-1:111122223333:cluster/shop"
          ecs = {
            task_definition_arn   = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders:7"
            capacity_providers    = { spot = { weight = 3 }, base = { base = 1 } }
            placement_constraints = [{ type = "memberOf", expression = "attribute:ecs.instance-type =~ t3.*" }]
            placement_strategies  = [{ type = "spread", field = "attribute:ecs.availability-zone" }]
          }
        }
      }
    }
  }

  assert {
    condition     = jsonencode(local.role_statements.RunTask1.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task-definition/orders", "arn:aws:ecs:us-east-1:111122223333:task-definition/orders:*"]) && jsonencode(local.role_statements.RunTask1.conditions[0].values) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:cluster/shop"]) && jsonencode(local.role_statements.RunTask0.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task-definition/orders:7"]) && jsonencode(local.role_statements.TagTask1.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task/shop/*"]) && !contains(keys(local.role_statements), "TagTask0") && jsonencode(local.role_statements.PassRolesToTasks.resources) == jsonencode(["arn:aws:iam::111122223333:role/execution", "arn:aws:iam::111122223333:role/task"]) && jsonencode(local.role_statements.PassRolesToTasks.conditions[0].values) == jsonencode(["ecs-tasks.amazonaws.com"])
    error_message = "The role may start only these tasks in this cluster."
  }

  assert {
    condition     = alltrue([for ecs in [aws_scheduler_schedule.this["fargate"].target[0].ecs_parameters[0]] : ecs.task_definition_arn == "arn:aws:ecs:us-east-1:111122223333:task-definition/orders" && ecs.task_count == 10 && ecs.launch_type == "FARGATE" && ecs.platform_version == "1.4.0" && ecs.group == "orders" && ecs.reference_id == "clean" && ecs.propagate_tags == "TASK_DEFINITION" && ecs.enable_ecs_managed_tags && ecs.enable_execute_command && ecs.tags == tomap({ Team = "orders" }) && ecs.network_configuration[0].subnets == toset(["subnet-1a"]) && ecs.network_configuration[0].security_groups == toset(["sg-1a"]) && ecs.network_configuration[0].assign_public_ip])
    error_message = "The Fargate settings must reach the target."
  }

  assert {
    condition     = alltrue([for ecs in [aws_scheduler_schedule.this["ec2"].target[0].ecs_parameters[0]] : ecs.launch_type == null && ecs.task_count == 1 && length(ecs.network_configuration) == 0 && { for provider in ecs.capacity_provider_strategy : provider.capacity_provider => [provider.weight, provider.base] } == { spot = [3, 0], base = [1, 1] } && [for constraint in ecs.placement_constraints : constraint.type] == ["memberOf"] && [for strategy in ecs.placement_strategy : [strategy.type, strategy.field]] == [["spread", "attribute:ecs.availability-zone"]]])
    error_message = "The EC2 settings must reach the target."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    schedules   = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].kms_key_arn == null && length(data.aws_kms_key.this) == 0 && toset(keys(local.role_statements)) == toset(["Sqs"])
    error_message = "aws_key uses the key of AWS, and the role needs no right on a key."
  }
}

run "own_role" {
  command = apply

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
    role      = { arn = "arn:aws:iam::111122223333:role/own" }
  }

  assert {
    condition     = length(module.role) == 0 && aws_scheduler_schedule.this["job"].target[0].role_arn == "arn:aws:iam::111122223333:role/own" && output.role_arn == "arn:aws:iam::111122223333:role/own"
    error_message = "Your own role must be used, and none is created."
  }
}

run "extended_role" {
  command = apply

  variables {
    schedules                = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }

  assert {
    condition     = length(module.role) == 1 && aws_scheduler_schedule.this["job"].target[0].role_arn == module.role[0].arn
    error_message = "The role must accept your policies."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } } }
    alarms    = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", disabled = ["target_errors"], thresholds = { dropped_invocations = 3 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["dropped_invocations", "throttled_invocations", "dead_letter_messages", "lost_runs"]) && local.alarms["dropped_invocations"].threshold == 3 && local.alarms["lost_runs"].threshold == 0
    error_message = "disabled skips an alarm, and thresholds change it."
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => alarm.metric_name } == { dropped_invocations = "InvocationDroppedCount", throttled_invocations = "InvocationThrottleCount", dead_letter_messages = "InvocationsSentToDeadLetterCount", lost_runs = "InvocationsFailedToBeSentToDeadLetterCount" } && alltrue([for alarm in values(local.alarms) : alarm.namespace == "AWS/Scheduler" && alarm.dimensions == { ScheduleGroup = "shop-dev-nightly" } && alarm.statistic == "Sum" && alarm.treat_missing_data == "notBreaching"])
    error_message = "Each alarm must watch this group."
  }
}

run "alarms_without_queue" {
  command   = apply
  state_key = "alarms"

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
    alarms    = { create = true }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["dropped_invocations", "target_errors", "throttled_invocations"])
    error_message = "Alarms for a dead-letter queue exist only with a queue."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:failed" } } }
    alarms    = { create = false }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "create = false turns all alarms off."
  }
}

run "china" {
  command = plan

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
    schedules   = { stop = { expression = "rate(1 day)", target = { type = "universal", input = "{}", universal = { service = "ec2", action = "stopInstances", iam_actions = ["ec2:StopInstances"], iam_resources = ["arn:aws-cn:ec2:cn-north-1:111122223333:instance/i-0123456789abcdef0"] } } } }
  }

  override_data {
    target = data.aws_partition.current
    values = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  override_data {
    target = data.aws_region.current
    values = { region = "cn-north-1" }
  }

  override_data {
    target = module.role[0].data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = aws_scheduler_schedule.this["stop"].target[0].arn == "arn:aws-cn:scheduler:::aws-sdk:ec2:stopInstances" && local.group_arn == "arn:aws-cn:scheduler:cn-north-1:111122223333:schedule-group/shop-dev-nightly"
    error_message = "ARNs must have the partition of China."
  }
}

run "limits" {
  command = plan

  variables {
    application = "a"
    name        = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
    schedules   = { a = { expression = "cron(0/15 8-17 L * ? 2027-2030)", flexible_window_minutes = 1440, timezone = "Etc/GMT+12", retry = { max_age_seconds = 86400, max_attempts = 185 }, target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", input = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" } } }
  }

  assert {
    condition     = length(aws_scheduler_schedule.this["a"].name) == 64 && aws_scheduler_schedule.this["a"].flexible_time_window[0].maximum_window_in_minutes == 1440
    error_message = "The longest accepted values must work."
  }
}

run "expression_0" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(1 minute)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "rate(1 minute)"
    error_message = "A valid expression must be accepted."
  }
}

run "expression_1" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(99 days)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "rate(99 days)"
    error_message = "A valid expression must be accepted."
  }
}

run "expression_2" {
  command = plan

  variables {
    schedules = { job = { expression = "cron(15 10 ? * 6L 2022-2023)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "cron(15 10 ? * 6L 2022-2023)"
    error_message = "A valid expression must be accepted."
  }
}

run "expression_3" {
  command = plan

  variables {
    schedules = { job = { expression = "cron(0 8 1W * ? *)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "cron(0 8 1W * ? *)"
    error_message = "A valid expression must be accepted."
  }
}

run "expression_4" {
  command = plan

  variables {
    schedules = { job = { expression = "cron(0 8 ? JAN,JUL TUE#2 *)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "cron(0 8 ? JAN,JUL TUE#2 *)"
    error_message = "A valid expression must be accepted."
  }
}

run "expression_5" {
  command = plan

  variables {
    schedules = { job = { expression = "at(2028-02-29T23:59:59)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  assert {
    condition     = aws_scheduler_schedule.this["job"].schedule_expression == "at(2028-02-29T23:59:59)"
    error_message = "A valid expression must be accepted."
  }
}

run "wrong_application" {
  command = plan

  variables {
    application = "Shop"
  }

  expect_failures = [var.application]
}

run "wrong_environment" {
  command = plan

  variables {
    environment = "production"
  }

  expect_failures = [var.environment]
}

run "wrong_name_end" {
  command = plan

  variables {
    name = "x-"
  }

  expect_failures = [var.name]
}

run "wrong_name_long" {
  command = plan

  variables {
    name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
  }

  expect_failures = [var.name]
}

run "wrong_tags_many" {
  command = plan

  variables {
    tags = { for index in range(47) : "tag${index}" => "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_key" {
  command = plan

  variables {
    tags = { "a!" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_tags_aws" {
  command = plan

  variables {
    tags = { "AWS:x" = "x" }
  }

  expect_failures = [var.tags]
}

run "wrong_encryption" {
  command = plan

  variables {
    encryption = "off"
  }

  expect_failures = [var.encryption]
}

run "wrong_kms_key_alias" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/x"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_missing" {
  command = plan

  variables {
    kms_key_arn = null
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_with_aws_key" {
  command = plan

  variables {
    encryption = "aws_key"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_label" {
  command = plan

  variables {
    schedules = { Job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_null" {
  command = plan

  variables {
    schedules = { job = null }
  }

  expect_failures = [var.schedules]
}

run "wrong_long" {
  command = plan

  variables {
    schedules = { jjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjjj = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_0" {
  command = plan

  variables {
    schedules = { job = { expression = "every day", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_1" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(0 days)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_2" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 weeks)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_3" {
  command = plan

  variables {
    schedules = { job = { expression = "cron(0 2 * * *)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_4" {
  command = plan

  variables {
    schedules = { job = { expression = "cron(0 2 * * * *)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_5" {
  command = plan

  variables {
    schedules = { job = { expression = "at(2027-02-30T08:00:00)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_expression_6" {
  command = plan

  variables {
    schedules = { job = { expression = "at(2027-03-01T08:00:00Z)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_timezone" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, timezone = "Berlin time" } }
  }

  expect_failures = [var.schedules]
}

run "wrong_description" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" } }
  }

  expect_failures = [var.schedules]
}

run "wrong_date" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, start_date = "2027-01-01" } }
  }

  expect_failures = [var.schedules]
}

run "wrong_dates" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, start_date = "2027-02-01T00:00:00Z", end_date = "2027-01-01T00:00:00Z" } }
  }

  expect_failures = [var.schedules]
}

run "wrong_date_once" {
  command = plan

  variables {
    schedules = { job = { expression = "at(2027-03-01T08:00:00)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, start_date = "2027-01-01T00:00:00Z" } }
  }

  expect_failures = [var.schedules]
}

run "wrong_window" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, flexible_window_minutes = 0 } }
  }

  expect_failures = [var.schedules]
}

run "wrong_window_long" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, flexible_window_minutes = 1441 } }
  }

  expect_failures = [var.schedules]
}

run "wrong_delete_without_end" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, delete_after_completion = true } }
  }

  expect_failures = [var.schedules]
}

run "wrong_retry_age" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, retry = { max_age_seconds = 59 } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_retry_attempts" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, retry = { max_attempts = 186 } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_queue_fifo" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:x.fifo" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_queue_key" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:x", kms_key_arn = "x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_type" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "inspector", arn = "arn:aws:inspector:us-east-1:111122223333:target/x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_no_arn" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_arn" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sns:us-east-1:111122223333:x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_new_bus" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "event-bus", arn = "arn:aws:events:us-east-1:111122223333:event-busv2/orders/abc", event = { source = "a", detail_type = "b" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_fifo_topic" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sns", arn = "arn:aws:sns:us-east-1:111122223333:x.fifo" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_missing" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_arn" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}", universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = ["*"] }, arn = "arn:aws:sqs:us-east-1:111122223333:x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_read" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}", universal = { service = "rds", action = "describeDBInstances", iam_actions = ["rds:StopDBInstance"], iam_resources = ["*"] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_service" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}", universal = { service = "cognito-idp", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = ["*"] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_star" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}", universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:*"], iam_resources = ["*"] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_resource" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "{}", universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = ["db:test"] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_universal_input" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "universal", input = "stop", universal = { service = "rds", action = "stopDBInstance", iam_actions = ["rds:StopDBInstance"], iam_resources = ["*"] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_input" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:x", input = "text" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_input_empty" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", input = "" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_key_type" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:x", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_key_alias" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", kms_key_arn = "alias/x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_pass_role" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", pass_role_arns = ["arn:aws:iam::111122223333:role/x"] } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_foreign_settings" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", kinesis = { partition_key = "x" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_ecs_missing" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_kinesis_missing" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_event_missing" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "event-bus", arn = "arn:aws:events:us-east-1:111122223333:event-bus/x" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_event_source" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "event-bus", arn = "arn:aws:events:us-east-1:111122223333:event-bus/x", event = { source = "aws.ec2", detail_type = "x" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_fifo_group" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs.fifo" } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_group_long" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs", sqs = { message_group_id = "ggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggg" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_task_definition" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "x" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_task_count" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", task_count = 11 } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_launch_type" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "LAMBDA" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_fargate_network" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "FARGATE" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_public_ip" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", network = { subnet_ids = ["subnet-1a"], assign_public_ip = true } } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_platform_version" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", platform_version = "1.4.0" } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_constraint" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", placement_constraints = [{ type = "memberOf" }] } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_parameter" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sagemaker-pipeline", arn = "arn:aws:sagemaker:us-east-1:111122223333:pipeline/x", sagemaker = { parameters = { "a b" = "x" } } } } }
  }

  expect_failures = [var.schedules]
}

run "wrong_target_region" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:eu-west-1:111122223333:x" } } }
  }

  expect_failures = [aws_scheduler_schedule.this]
}

run "wrong_queue_region" {
  command = plan

  variables {
    schedules = { job = { expression = "rate(5 minutes)", target = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:jobs" }, dead_letter_queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:x" } } }
  }

  expect_failures = [aws_scheduler_schedule.this]
}

run "wrong_role_arn" {
  command = plan

  variables {
    role = { arn = "x" }
  }

  expect_failures = [var.role]
}

run "wrong_role_policies" {
  command = plan

  variables {
    role                = { arn = "arn:aws:iam::111122223333:role/x" }
    managed_policy_arns = ["arn:aws:iam::111122223333:policy/x"]
  }

  expect_failures = [var.role]
}

run "wrong_managed_policy" {
  command = plan

  variables {
    managed_policy_arns = ["x"]
  }

  expect_failures = [var.managed_policy_arns]
}

run "wrong_boundary" {
  command = plan

  variables {
    permissions_boundary_arn = "x"
  }

  expect_failures = [var.permissions_boundary_arn]
}

run "wrong_alarm_topic" {
  command = plan

  variables {
    alarms = { sns_topic_arn = "x" }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_key" {
  command = plan

  variables {
    alarms = { disabled = ["errors"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    alarms = { thresholds = { target_errors = -1 } }
  }

  expect_failures = [var.alarms]
}

run "key_disabled" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_account" {
  command = plan

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "444455556666" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_region" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [data.aws_kms_key.this]
}
