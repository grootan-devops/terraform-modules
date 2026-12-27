variables {
  application = "shop"
  environment = "dev"
  name        = "orders"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_event_rule" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:rule/mocked" }
  }

  mock_resource "aws_cloudwatch_event_bus" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders" }
  }

  mock_resource "aws_cloudwatch_event_api_destination" {
    defaults = { arn = "arn:aws:events:us-east-1:111122223333:api-destination/shop-dev-orders-crm/11111111-1111-4111-8111-111111111111" }
  }

  mock_resource "aws_cloudwatch_event_endpoint" {
    defaults = { endpoint_url = "https://abcde.veo.endpoint.events.amazonaws.com/" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/vendedlogs/rules/shop-dev-orders/event-bus" }
  }

  mock_resource "aws_cloudwatch_log_delivery_destination" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:delivery-destination:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = length(aws_cloudwatch_event_bus.this) == 0 && length(aws_cloudwatch_event_bus_policy.this) == 0 && length(aws_cloudwatch_event_archive.this) == 0 && length(aws_cloudwatch_event_api_destination.this) == 0 && length(aws_cloudwatch_event_endpoint.this) == 0 && length(aws_cloudwatch_event_rule.this) == 0 && length(aws_cloudwatch_event_target.this) == 0 && length(aws_lambda_permission.this) == 0 && length(module.target_role) == 0 && length(module.replication_role) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery_source.this) == 0 && length(aws_cloudwatch_log_delivery_destination.this) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "Without rules nothing is created, and no key is needed."
  }

  assert {
    condition     = length(output.ids) == 0 && length(output.arns) == 0 && output.bus_name == "default" && output.bus_arn == "arn:aws:events:us-east-1:111122223333:event-bus/default" && output.role_arn == null && length(output.api_destination_arns) == 0 && output.global_endpoint_id == null && length(output.alarm_arns) == 0
    error_message = "The outputs name the default bus."
  }

  assert {
    condition     = jsondecode(output.publisher_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "SendEvents", Effect = "Allow", Action = "events:PutEvents", Resource = ["arn:aws:events:us-east-1:111122223333:event-bus/default"] }] }
    error_message = "A publisher may send events to this bus only."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                     = null
    encryption               = null
    kms_key_arn              = null
    bus_name                 = null
    classic_bus              = null
    publishers               = null
    archives                 = null
    global_endpoint          = null
    api_destinations         = null
    rules                    = null
    role                     = null
    managed_policy_arns      = null
    permissions_boundary_arn = null
    bus_logs                 = null
    alarms                   = null
  }

  assert {
    condition     = length(aws_cloudwatch_event_bus.this) == 0 && length(aws_cloudwatch_event_bus_policy.this) == 0 && length(aws_cloudwatch_event_archive.this) == 0 && length(aws_cloudwatch_event_api_destination.this) == 0 && length(aws_cloudwatch_event_endpoint.this) == 0 && length(aws_cloudwatch_event_rule.this) == 0 && length(aws_cloudwatch_event_target.this) == 0 && length(aws_lambda_permission.this) == 0 && length(module.target_role) == 0 && length(module.replication_role) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery_source.this) == 0 && length(aws_cloudwatch_log_delivery_destination.this) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    kms_key_arn      = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus      = { description = null, dead_letter_queue = null, partner_event_source = null }
    bus_logs         = { create = null, level = null, include_detail = null, retention_in_days = null }
    alarms           = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    publishers       = { Partner = { arn = "arn:aws:iam::444455556666:root", organization_id = null, sources = null } }
    archives         = { all = { description = null, pattern = null, retention_days = null } }
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com/events", method = null, calls_per_second = null, description = null } }
    rules = {
      paid = {
        pattern          = jsonencode({ source = ["shop.orders"] })
        description      = null
        enabled          = null
        read_only_events = null
        targets = {
          queue = {
            type              = "sqs"
            arn               = "arn:aws:sqs:us-east-1:111122223333:orders"
            api_destination   = null
            use_role          = null
            kms_key_arn       = null
            pass_role_arns    = null
            input             = null
            input_path        = null
            input_transformer = null
            retry             = null
            dead_letter_queue = null
            sqs               = null
            kinesis           = null
            http              = null
            batch             = null
            ecs               = null
            run_command       = null
            redshift          = null
            sagemaker         = null
            appsync           = null
          }
        }
      }
      empty = { pattern = jsonencode({ source = ["shop.orders"] }), targets = null }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/queue"].retry_policy[0].maximum_event_age_in_seconds == 86400 && aws_cloudwatch_event_target.this["paid/queue"].retry_policy[0].maximum_retry_attempts == 185 && aws_cloudwatch_event_target.this["paid/queue"].role_arn == null && aws_cloudwatch_event_rule.this["paid"].state == "ENABLED" && length(aws_cloudwatch_event_target.this) == 1
    error_message = "null fields must be the same as not set."
  }

  assert {
    condition     = aws_cloudwatch_event_archive.this["all"].retention_days == 7 && aws_cloudwatch_event_api_destination.this["crm"].http_method == "POST" && aws_cloudwatch_event_api_destination.this["crm"].invocation_rate_limit_per_second == 300 && aws_cloudwatch_event_bus.this[0].log_config[0].level == "OFF" && length(output.alarm_arns) == 0
    error_message = "null fields must be the same as not set."
  }
}

run "default_bus" {
  command   = apply
  state_key = "simple"

  variables {
    rules = {
      paid = {
        pattern     = jsonencode({ source = ["shop.orders"] })
        description = "Paid orders."
        targets = {
          function = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders:live" }
          queue    = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" }, retry = { max_age_seconds = 60, max_attempts = 0 } }
          topic    = { type = "sns", arn = "arn:aws:sns:us-east-1:111122223333:orders", input_path = "$.detail" }
          log      = { type = "log-group", arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/events/orders", input_transformer = { paths = { time = "$.time" }, template = "{\"timestamp\":<time>,\"message\":\"paid\"}" } }
          api      = { type = "api-gateway", arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders/*", http = { headers = { X-Source = "events" }, path_values = ["$.detail.id"], query = { kind = "paid" } } }
        }
      }
    }
    tags = { Team = "orders", Environment = "wrong" }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.this["paid"].name == "shop-dev-orders-paid" && aws_cloudwatch_event_rule.this["paid"].description == "Paid orders." && aws_cloudwatch_event_rule.this["paid"].event_bus_name == "default" && jsondecode(aws_cloudwatch_event_rule.this["paid"].event_pattern) == { source = ["shop.orders"] } && aws_cloudwatch_event_rule.this["paid"].state == "ENABLED"
    error_message = "The rule must have its name, pattern and state on the default bus."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.this["paid"].tags == tomap({ Team = "orders", Application = "shop", Environment = "dev", Name = "shop-dev-orders-paid", ManagedBy = "Terraform" })
    error_message = "The governance tags must win."
  }

  assert {
    condition     = length(aws_cloudwatch_event_target.this) == 5 && alltrue([for target in values(aws_cloudwatch_event_target.this) : target.role_arn == null && target.event_bus_name == "default" && target.rule == "shop-dev-orders-paid"]) && length(module.target_role) == 0 && output.role_arn == null
    error_message = "These five types need no role."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/function"].arn == "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders:live" && aws_cloudwatch_event_target.this["paid/function"].target_id == "function" && length(aws_cloudwatch_event_target.this["paid/function"].dead_letter_config) == 0 && aws_cloudwatch_event_target.this["paid/function"].retry_policy[0].maximum_event_age_in_seconds == 86400 && aws_cloudwatch_event_target.this["paid/function"].retry_policy[0].maximum_retry_attempts == 185
    error_message = "The function gets the event for 24 hours."
  }

  assert {
    condition     = length(aws_lambda_permission.this) == 1 && aws_lambda_permission.this["paid/function"].function_name == "arn:aws:lambda:us-east-1:111122223333:function:shop-dev-orders" && aws_lambda_permission.this["paid/function"].qualifier == "live" && aws_lambda_permission.this["paid/function"].principal == "events.amazonaws.com" && aws_lambda_permission.this["paid/function"].action == "lambda:InvokeFunction" && aws_lambda_permission.this["paid/function"].source_arn == "arn:aws:events:us-east-1:111122223333:rule/mocked" && aws_lambda_permission.this["paid/function"].statement_id == "shop-dev-orders-paid-function-${substr(md5("paid/function"), 0, 8)}"
    error_message = "Only this rule may call the function."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/queue"].dead_letter_config[0].arn == "arn:aws:sqs:us-east-1:111122223333:orders-dlq" && aws_cloudwatch_event_target.this["paid/queue"].retry_policy[0].maximum_event_age_in_seconds == 60 && aws_cloudwatch_event_target.this["paid/queue"].retry_policy[0].maximum_retry_attempts == 0 && length(aws_cloudwatch_event_target.this["paid/queue"].sqs_target) == 0
    error_message = "Dead-letter queue and retry must reach the target."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/topic"].input_path == "$.detail" && aws_cloudwatch_event_target.this["paid/log"].input_transformer[0].input_paths == tomap({ time = "$.time" }) && aws_cloudwatch_event_target.this["paid/log"].input_transformer[0].input_template == "{\"timestamp\":<time>,\"message\":\"paid\"}"
    error_message = "input_path and input_transformer must reach the target."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/api"].http_target[0].header_parameters == tomap({ X-Source = "events" }) && aws_cloudwatch_event_target.this["paid/api"].http_target[0].path_parameter_values == tolist(["$.detail.id"]) && aws_cloudwatch_event_target.this["paid/api"].http_target[0].query_string_parameters == tomap({ kind = "paid" })
    error_message = "The HTTP settings must reach the target."
  }

  assert {
    condition     = output.arns == tomap({ paid = "arn:aws:events:us-east-1:111122223333:rule/mocked" }) && toset(keys(output.ids)) == toset(["paid"])
    error_message = "The outputs must name the rule."
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "Alarms are off by default."
  }
}

run "targets_off" {
  command   = apply
  state_key = "simple"

  variables {
    rules = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_target.this) == 0 && length(aws_lambda_permission.this) == 0 && aws_cloudwatch_event_rule.this["paid"].name == "shop-dev-orders-paid"
    error_message = "The targets go, and the rule stays."
  }
}

run "states" {
  command = apply

  variables {
    rules = {
      off   = { pattern = jsonencode({ source = ["shop.orders"] }), enabled = false, read_only_events = true }
      reads = { pattern = jsonencode({ source = ["shop.orders"] }), read_only_events = true }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.this["off"].state == "DISABLED" && aws_cloudwatch_event_rule.this["reads"].state == "ENABLED_WITH_ALL_CLOUDTRAIL_MANAGEMENT_EVENTS"
    error_message = "enabled and read_only_events must set the state."
  }
}

run "existing_bus" {
  command = apply

  variables {
    bus_name = "shop-dev-shared"
    rules    = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { flow = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders" } } } }
  }

  assert {
    condition     = aws_cloudwatch_event_rule.this["paid"].event_bus_name == "shop-dev-shared" && aws_cloudwatch_event_target.this["paid/flow"].event_bus_name == "shop-dev-shared" && output.bus_name == "shop-dev-shared" && output.bus_arn == "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-shared" && length(aws_cloudwatch_event_bus.this) == 0 && length(data.aws_kms_key.this) == 0
    error_message = "The rule must be on the bus that exists already."
  }

  assert {
    condition     = local.rule_arn_prefix == "arn:aws:events:us-east-1:111122223333:rule/shop-dev-shared"
    error_message = "The role trusts only rules of this bus."
  }
}

run "role_targets_1" {
  command   = apply
  state_key = "roles"

  variables {
    rules = {
      one = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          flow     = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders", input = jsonencode({ kind = "paid" }) }
          stream   = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/orders", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", kinesis = { partition_key_path = "$.detail.customer" } }
          files    = { type = "firehose", arn = "arn:aws:firehose:us-east-1:111122223333:deliverystream/orders" }
          build    = { type = "codebuild", arn = "arn:aws:codebuild:us-east-1:111122223333:project/orders" }
          pipeline = { type = "codepipeline", arn = "arn:aws:codepipeline:us-east-1:111122223333:orders" }
        }
      }
      two = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          workflow = { type = "glue-workflow", arn = "arn:aws:glue:us-east-1:111122223333:workflow/orders" }
          image    = { type = "image-builder", arn = "arn:aws:imagebuilder:us-east-1:111122223333:image-pipeline/orders" }
          model    = { type = "sagemaker-pipeline", arn = "arn:aws:sagemaker:us-east-1:111122223333:pipeline/orders", sagemaker = { parameters = { Kind = "paid" } } }
          runbook  = { type = "ssm-automation", arn = "arn:aws:ssm:us-east-1:111122223333:automation-definition/repair:$DEFAULT", pass_role_arns = ["arn:aws:iam::111122223333:role/repair"] }
          bus      = { type = "event-bus", arn = "arn:aws:events:us-east-1:111122223333:event-busv2/orders/EXAMPLE1234567890abcdef", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
        }
      }
      three = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          other-region     = { type = "event-bus", arn = "arn:aws:events:eu-west-1:111122223333:event-bus/orders" }
          other-account    = { type = "event-bus", arn = "arn:aws:events:us-east-1:444455556666:event-bus/orders" }
          partner-queue    = { type = "sqs", arn = "arn:aws:sqs:us-east-1:444455556666:orders.fifo", use_role = true, kms_key_arn = "arn:aws:kms:us-east-1:444455556666:key/11111111-1111-4111-8111-111111111111", sqs = { message_group_id = "orders" } }
          partner-function = { type = "lambda", arn = "arn:aws:lambda:us-east-1:444455556666:function:orders", use_role = true }
          partner-topic    = { type = "sns", arn = "arn:aws:sns:us-east-1:444455556666:orders", use_role = true }
        }
      }
      four = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          api = { type = "api-gateway", arn = "arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders", use_role = true }
        }
      }
    }
  }

  assert {
    condition     = length(module.target_role) == 1 && output.role_arn == module.target_role[0].arn && module.target_role[0].name == "shop-dev-orders-rules-targets-us-east-1" && alltrue([for target in values(aws_cloudwatch_event_target.this) : target.role_arn == module.target_role[0].arn]) && length(aws_lambda_permission.this) == 0
    error_message = "All these targets use the one role, and the function gets no permission."
  }

  assert {
    condition     = jsonencode(local.target_statements.StepFunctions.actions) == jsonencode(["states:StartExecution"]) && jsonencode(local.target_statements.StepFunctions.resources) == jsonencode(["arn:aws:states:us-east-1:111122223333:stateMachine:orders"]) && jsonencode(local.target_statements.Kinesis.actions) == jsonencode(["kinesis:PutRecord"]) && jsonencode(local.target_statements.Kinesis.resources) == jsonencode(["arn:aws:kinesis:us-east-1:111122223333:stream/orders"]) && jsonencode(local.target_statements.Firehose.actions) == jsonencode(["firehose:PutRecord", "firehose:PutRecordBatch"]) && jsonencode(local.target_statements.Codebuild.actions) == jsonencode(["codebuild:StartBuild", "codebuild:StartBuildBatch"]) && jsonencode(local.target_statements.Codepipeline.actions) == jsonencode(["codepipeline:StartPipelineExecution"])
    error_message = "Each type has only its own action on its own target."
  }

  assert {
    condition     = jsonencode(local.target_statements.GlueWorkflow.actions) == jsonencode(["glue:notifyEvent"]) && jsonencode(local.target_statements.ImageBuilder.actions) == jsonencode(["imagebuilder:StartImagePipelineExecution"]) && jsonencode(local.target_statements.SagemakerPipeline.actions) == jsonencode(["sagemaker:StartPipelineExecution"]) && jsonencode(local.target_statements.SsmAutomation.actions) == jsonencode(["ssm:StartAutomationExecution"]) && jsonencode(local.target_statements.ApiGateway.actions) == jsonencode(["execute-api:Invoke"]) && jsonencode(local.target_statements.ApiGateway.resources) == jsonencode(["arn:aws:execute-api:us-east-1:111122223333:a1b2c3d4e5/prod/POST/orders"])
    error_message = "Each type has only its own action on its own target."
  }

  assert {
    condition     = jsonencode(local.target_statements.EventBus.actions) == jsonencode(["events:PutEvents", "events:PutRawEvents"]) && toset(local.target_statements.EventBus.resources) == toset(["arn:aws:events:us-east-1:111122223333:event-busv2/orders/EXAMPLE1234567890abcdef", "arn:aws:events:eu-west-1:111122223333:event-bus/orders", "arn:aws:events:us-east-1:444455556666:event-bus/orders"]) && jsonencode(local.target_statements.Sqs.resources) == jsonencode(["arn:aws:sqs:us-east-1:444455556666:orders.fifo"]) && jsonencode(local.target_statements.Sqs.actions) == jsonencode(["sqs:SendMessage"]) && jsonencode(local.target_statements.Lambda.actions) == jsonencode(["lambda:InvokeFunction"]) && jsonencode(local.target_statements.Sns.actions) == jsonencode(["sns:Publish"])
    error_message = "Other buses, accounts and Regions are named one by one."
  }

  assert {
    condition     = jsonencode(local.target_statements.PassRolesToAutomation.actions) == jsonencode(["iam:PassRole"]) && jsonencode(local.target_statements.PassRolesToAutomation.resources) == jsonencode(["arn:aws:iam::111122223333:role/repair"]) && jsonencode(local.target_statements.PassRolesToAutomation.conditions[0].values) == jsonencode(["ssm.amazonaws.com"]) && !contains(keys(local.target_statements), "PassRolesToTasks")
    error_message = "The role may pass on only the given role, and only to Systems Manager."
  }

  assert {
    condition     = toset(local.target_statements.UseKeys.resources) == toset(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", "arn:aws:kms:us-east-1:444455556666:key/11111111-1111-4111-8111-111111111111"]) && jsonencode(local.target_statements.UseKeys.actions) == jsonencode(["kms:Decrypt", "kms:GenerateDataKey"]) && local.target_statements.UseKeys.conditions[0].variable == "kms:ViaService" && contains(local.target_statements.UseKeys.conditions[0].values, "sqs.*.amazonaws.com") && contains(local.target_statements.UseKeys.conditions[0].values, "events.*.amazonaws.com")
    error_message = "The role may use the keys of the targets only through these services."
  }

  assert {
    condition     = length(local.target_statements) == 16
    error_message = "No other statement."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["one/flow"].input == "{\"kind\":\"paid\"}" && aws_cloudwatch_event_target.this["one/stream"].kinesis_target[0].partition_key_path == "$.detail.customer" && [for parameter in aws_cloudwatch_event_target.this["two/model"].sagemaker_pipeline_target[0].pipeline_parameter_list : [parameter.name, parameter.value]] == [["Kind", "paid"]] && aws_cloudwatch_event_target.this["three/partner-queue"].sqs_target[0].message_group_id == "orders"
    error_message = "The settings must reach the target."
  }
}

run "role_off" {
  command   = apply
  state_key = "roles"

  variables {
    rules = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  assert {
    condition     = length(module.target_role) == 0 && output.role_arn == null
    error_message = "Without such targets the role goes."
  }
}

run "role_targets_2" {
  command = apply

  variables {
    rules = {
      one = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          job       = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/orders", batch = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/orders", job_name = "paid", array_size = 2, attempts = 10 } }
          fixed-job = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/orders", batch = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/orders:3", job_name = "paid" } }
          nodes     = { type = "run-command", arn = "arn:aws:ssm:us-east-1::document/AWS-RunShellScript", input = jsonencode({ commands = ["date"] }), run_command = { instance_ids = ["i-0123456789abcdef0", "mi-0123456789abcdef0"] } }
          fleet     = { type = "run-command", arn = "arn:aws:ssm:us-east-1:111122223333:document/repair", run_command = { instance_tags = { Role = ["web", "app"] } } }
          graph     = { type = "appsync", arn = "arn:aws:appsync:us-east-1:111122223333:endpoints/graphql-api/a1b2c3", appsync = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/d4e5f6", mutation = "mutation Paid($id: ID!) { paid(id: $id) { id } }" } }
        }
      }
      two = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          cluster        = { type = "redshift", arn = "arn:aws:redshift:us-east-1:111122223333:cluster:orders", redshift = { database = "orders", sql = "select 1;", db_user = "events" } }
          cluster-secret = { type = "redshift", arn = "arn:aws:redshift:us-east-1:111122223333:cluster:orders", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111", redshift = { database = "orders", sql = "select 1;", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-AbCdEf", send_event = true } }
          serverless     = { type = "redshift", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/a1b2c3d4", redshift = { database = "orders", sql = "select 1;" } }
        }
      }
      three = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          fargate = {
            type           = "ecs"
            arn            = "arn:aws:ecs:us-east-1:111122223333:cluster/shop"
            pass_role_arns = ["arn:aws:iam::111122223333:role/execution", "arn:aws:iam::111122223333:role/task"]
            ecs = {
              task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders"
              task_count          = 2
              launch_type         = "FARGATE"
              platform_version    = "1.4.0"
              network             = { subnet_ids = ["subnet-1a"], security_group_ids = ["sg-1a"], assign_public_ip = true }
              group               = "orders"
              tags                = { Team = "orders" }
              propagate_tags      = true
              managed_tags        = true
              execute_command     = true
            }
          }
          ec2 = {
            type = "ecs"
            arn  = "arn:aws:ecs:us-east-1:111122223333:cluster/shop"
            ecs = {
              task_definition_arn   = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders:7"
              capacity_providers    = { spot = { weight = 3 }, base = { base = 1 } }
              placement_constraints = [{ type = "distinctInstance" }, { type = "memberOf", expression = "attribute:ecs.instance-type =~ t3.*" }]
              placement_strategies  = [{ type = "spread", field = "attribute:ecs.availability-zone" }, { type = "random" }]
            }
          }
        }
      }
    }
  }

  assert {
    condition     = jsonencode(local.target_statements.Batch.actions) == jsonencode(["batch:SubmitJob"]) && toset(local.target_statements.Batch.resources) == toset(["arn:aws:batch:us-east-1:111122223333:job-queue/orders", "arn:aws:batch:us-east-1:111122223333:job-definition/orders", "arn:aws:batch:us-east-1:111122223333:job-definition/orders:*", "arn:aws:batch:us-east-1:111122223333:job-definition/orders:3"])
    error_message = "The role may start only this job in this queue."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["one/job"].batch_target[0].job_definition == "arn:aws:batch:us-east-1:111122223333:job-definition/orders" && aws_cloudwatch_event_target.this["one/job"].batch_target[0].job_name == "paid" && aws_cloudwatch_event_target.this["one/job"].batch_target[0].array_size == 2 && aws_cloudwatch_event_target.this["one/job"].batch_target[0].job_attempts == 10 && aws_cloudwatch_event_target.this["one/fixed-job"].batch_target[0].array_size == null
    error_message = "The job settings must reach the target."
  }

  assert {
    condition = { for sid, statement in local.target_statements : sid => jsonencode([statement.actions, statement.resources, statement.conditions]) if startswith(sid, "RunDocument") || startswith(sid, "RunOnNodes") } == {
      RunDocument1 = jsonencode([["ssm:SendCommand"], ["arn:aws:ssm:us-east-1:*:document/repair"], []])
      RunDocument4 = jsonencode([["ssm:SendCommand"], ["arn:aws:ssm:us-east-1:*:document/AWS-RunShellScript"], []])
      RunOnNodes1  = jsonencode([["ssm:SendCommand"], ["arn:aws:ec2:us-east-1:111122223333:instance/*", "arn:aws:ssm:us-east-1:111122223333:managed-instance/*"], [{ test = "StringEquals", variable = "aws:ResourceTag/Role", values = ["web", "app"] }]])
      RunOnNodes4  = jsonencode([["ssm:SendCommand"], ["arn:aws:ec2:us-east-1:111122223333:instance/i-0123456789abcdef0", "arn:aws:ssm:us-east-1:111122223333:managed-instance/mi-0123456789abcdef0"], []])
    }
    error_message = "Run Command reaches only the given nodes or tags."
  }

  assert {
    condition     = [for target in aws_cloudwatch_event_target.this["one/nodes"].run_command_targets : [target.key, target.values]] == [["InstanceIds", tolist(["i-0123456789abcdef0", "mi-0123456789abcdef0"])]] && [for target in aws_cloudwatch_event_target.this["one/fleet"].run_command_targets : [target.key, target.values]] == [["tag:Role", tolist(["web", "app"])]]
    error_message = "The nodes and tags must reach the target."
  }

  assert {
    condition     = jsonencode(local.target_statements.SendMutation2.actions) == jsonencode(["appsync:GraphQL"]) && jsonencode(local.target_statements.SendMutation2.resources) == jsonencode(["arn:aws:appsync:us-east-1:111122223333:apis/d4e5f6/types/Mutation/*"]) && startswith(aws_cloudwatch_event_target.this["one/graph"].appsync_target[0].graphql_operation, "mutation Paid")
    error_message = "Only mutations of this API."
  }

  assert {
    condition     = jsonencode(local.target_statements.SqlLogin7.actions) == jsonencode(["redshift:GetClusterCredentials"]) && jsonencode(local.target_statements.SqlLogin7.resources) == jsonencode(["arn:aws:redshift:us-east-1:111122223333:dbuser:orders/events", "arn:aws:redshift:us-east-1:111122223333:dbname:orders/orders"]) && jsonencode(local.target_statements.SqlLogin8.actions) == jsonencode(["secretsmanager:GetSecretValue"]) && jsonencode(local.target_statements.SqlLogin8.resources) == jsonencode(["arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-AbCdEf"]) && jsonencode(local.target_statements.SqlLogin9.actions) == jsonencode(["redshift-serverless:GetCredentials"]) && jsonencode(local.target_statements.SqlOn7.actions) == jsonencode(["redshift-data:ExecuteStatement"]) && jsonencode(local.target_statements.SqlOn9.resources) == jsonencode(["arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/a1b2c3d4"])
    error_message = "Each login has only the right that it needs."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["two/cluster"].redshift_target[0].database == "orders" && aws_cloudwatch_event_target.this["two/cluster"].redshift_target[0].db_user == "events" && aws_cloudwatch_event_target.this["two/cluster"].redshift_target[0].sql == "select 1;" && aws_cloudwatch_event_target.this["two/cluster"].redshift_target[0].statement_name == "shop-dev-orders-two" && aws_cloudwatch_event_target.this["two/cluster-secret"].redshift_target[0].secrets_manager_arn == "arn:aws:secretsmanager:us-east-1:111122223333:secret:orders-AbCdEf" && aws_cloudwatch_event_target.this["two/cluster-secret"].redshift_target[0].with_event && !aws_cloudwatch_event_target.this["two/cluster"].redshift_target[0].with_event
    error_message = "The SQL settings must reach the target, with the name of the rule, as Redshift wants."
  }

  assert {
    condition     = jsonencode(local.target_statements.RunTask6.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task-definition/orders", "arn:aws:ecs:us-east-1:111122223333:task-definition/orders:*"]) && local.target_statements.RunTask6.conditions[0].variable == "ecs:cluster" && jsonencode(local.target_statements.RunTask6.conditions[0].values) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:cluster/shop"]) && jsonencode(local.target_statements.RunTask5.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task-definition/orders:7"]) && jsonencode(local.target_statements.TagTask6.resources) == jsonencode(["arn:aws:ecs:us-east-1:111122223333:task/shop/*"]) && jsonencode(local.target_statements.TagTask6.conditions[0].values) == jsonencode(["RunTask"]) && !contains(keys(local.target_statements), "TagTask5") && jsonencode(local.target_statements.PassRolesToTasks.resources) == jsonencode(["arn:aws:iam::111122223333:role/execution", "arn:aws:iam::111122223333:role/task"]) && jsonencode(local.target_statements.PassRolesToTasks.conditions[0].values) == jsonencode(["ecs-tasks.amazonaws.com"])
    error_message = "The role may start only these tasks in this cluster."
  }

  assert {
    condition     = alltrue([for ecs in [aws_cloudwatch_event_target.this["three/fargate"].ecs_target[0]] : ecs.task_definition_arn == "arn:aws:ecs:us-east-1:111122223333:task-definition/orders" && ecs.task_count == 2 && ecs.launch_type == "FARGATE" && ecs.platform_version == "1.4.0" && ecs.group == "orders" && ecs.propagate_tags == "TASK_DEFINITION" && ecs.enable_ecs_managed_tags && ecs.enable_execute_command && ecs.tags == tomap({ Team = "orders" }) && ecs.network_configuration[0].subnets == toset(["subnet-1a"]) && ecs.network_configuration[0].security_groups == toset(["sg-1a"]) && ecs.network_configuration[0].assign_public_ip])
    error_message = "The Fargate settings must reach the target."
  }

  assert {
    condition     = alltrue([for ecs in [aws_cloudwatch_event_target.this["three/ec2"].ecs_target[0]] : ecs.launch_type == null && ecs.task_count == 1 && ecs.propagate_tags == null && !ecs.enable_execute_command && length(ecs.network_configuration) == 0 && { for provider in ecs.capacity_provider_strategy : provider.capacity_provider => [provider.weight, provider.base] } == { spot = [3, 0], base = [1, 1] } && [for constraint in ecs.placement_constraint : constraint.type if constraint.expression != null] == ["memberOf"] && [for strategy in ecs.ordered_placement_strategy : strategy.type] == ["spread", "random"] && ecs.ordered_placement_strategy[0].field == "attribute:ecs.availability-zone"])
    error_message = "The EC2 settings must reach the target."
  }
}

run "api_destination" {
  command   = apply
  state_key = "api"

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com/events/*", method = "PUT", calls_per_second = 5, description = "CRM." } }
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          crm   = { type = "api-destination", api_destination = "crm", http = { path_values = ["$.detail.id"] } }
          other = { type = "api-destination", arn = "arn:aws:events:us-east-1:111122223333:api-destination/other/11111111-1111-4111-8111-111111111111" }
        }
      }
    }
  }

  assert {
    condition     = aws_cloudwatch_event_api_destination.this["crm"].name == "shop-dev-orders-crm" && aws_cloudwatch_event_api_destination.this["crm"].connection_arn == "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111" && aws_cloudwatch_event_api_destination.this["crm"].invocation_endpoint == "https://crm.example.com/events/*" && aws_cloudwatch_event_api_destination.this["crm"].http_method == "PUT" && aws_cloudwatch_event_api_destination.this["crm"].invocation_rate_limit_per_second == 5 && aws_cloudwatch_event_api_destination.this["crm"].description == "CRM."
    error_message = "The address must use your connection."
  }

  assert {
    condition     = aws_cloudwatch_event_target.this["paid/crm"].arn == aws_cloudwatch_event_api_destination.this["crm"].arn && output.api_destination_arns == tomap({ crm = "arn:aws:events:us-east-1:111122223333:api-destination/shop-dev-orders-crm/11111111-1111-4111-8111-111111111111" })
    error_message = "The target must be the address of this call."
  }

  assert {
    condition     = jsonencode(local.target_statements.ApiDestination.actions) == jsonencode(["events:InvokeApiDestination"]) && toset(local.target_statements.ApiDestination.resources) == toset(["arn:aws:events:us-east-1:111122223333:api-destination/shop-dev-orders-crm", "arn:aws:events:us-east-1:111122223333:api-destination/shop-dev-orders-crm/*", "arn:aws:events:us-east-1:111122223333:api-destination/other", "arn:aws:events:us-east-1:111122223333:api-destination/other/*"])
    error_message = "The role may call only these addresses."
  }
}

run "api_destination_off" {
  command   = apply
  state_key = "api"

  assert {
    condition     = length(aws_cloudwatch_event_api_destination.this) == 0 && length(output.api_destination_arns) == 0
    error_message = "The address goes."
  }
}

run "classic_bus" {
  command   = apply
  state_key = "bus"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = { description = "Orders.", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" } }
    publishers = {
      Partner      = { arn = "arn:aws:iam::444455556666:root", sources = ["partner.billing"] }
      Role         = { arn = "arn:aws:iam::777788889999:role/app" }
      Organization = { organization_id = "o-a1b2c3d4e5", sources = ["shop.orders", "shop.stock"] }
    }
    archives        = { week = { description = "Paid orders.", pattern = jsonencode({ source = ["shop.orders"] }), retention_days = 14 }, all = { retention_days = 0 } }
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/11111111-1111-4111-8111-111111111111", description = "Two Regions." }
    bus_logs        = { create = true, level = "TRACE", include_detail = true, retention_in_days = 7 }
    rules           = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { flow = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders" } } } }
  }

  assert {
    condition     = aws_cloudwatch_event_bus.this[0].name == "shop-dev-orders" && aws_cloudwatch_event_bus.this[0].description == "Orders." && aws_cloudwatch_event_bus.this[0].event_source_name == null && aws_cloudwatch_event_bus.this[0].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_cloudwatch_event_bus.this[0].dead_letter_config[0].arn == "arn:aws:sqs:us-east-1:111122223333:orders-dlq" && aws_cloudwatch_event_bus.this[0].log_config[0].level == "TRACE" && aws_cloudwatch_event_bus.this[0].log_config[0].include_detail == "FULL" && aws_cloudwatch_event_bus.this[0].tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-orders", ManagedBy = "Terraform" })
    error_message = "The bus must have its name, key, queue, logs and tags."
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_bus_policy.this[0].policy) == { Version = "2012-10-17", Statement = [{ Sid = "Organization", Effect = "Allow", Principal = { AWS = "*" }, Action = "events:PutEvents", Resource = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders", Condition = { StringEquals = { "aws:PrincipalOrgID" = "o-a1b2c3d4e5" }, "ForAllValues:StringEquals" = { "events:source" = ["shop.orders", "shop.stock"] } } }, { Sid = "Partner", Effect = "Allow", Principal = { AWS = "arn:aws:iam::444455556666:root" }, Action = "events:PutEvents", Resource = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders", Condition = { "ForAllValues:StringEquals" = { "events:source" = ["partner.billing"] } } }, { Sid = "Role", Effect = "Allow", Principal = { AWS = "arn:aws:iam::777788889999:role/app" }, Action = "events:PutEvents", Resource = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders" }] } && aws_cloudwatch_event_bus_policy.this[0].event_bus_name == "shop-dev-orders"
    error_message = "The policy must name exactly the given accounts and sources."
  }

  assert {
    condition     = aws_cloudwatch_event_archive.this["week"].name == "shop-dev-orders-week" && aws_cloudwatch_event_archive.this["week"].description == "Paid orders." && jsondecode(aws_cloudwatch_event_archive.this["week"].event_pattern) == { source = ["shop.orders"] } && aws_cloudwatch_event_archive.this["week"].retention_days == 14 && aws_cloudwatch_event_archive.this["week"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_cloudwatch_event_archive.this["week"].event_source_arn == aws_cloudwatch_event_bus.this[0].arn && aws_cloudwatch_event_archive.this["all"].retention_days == 0 && jsondecode(aws_cloudwatch_event_archive.this["all"].event_pattern) == { source = [{ exists = true }] } && aws_cloudwatch_event_archive.this["all"].description == "Events of the bus shop-dev-orders."
    error_message = "The archives must be on this bus, with your key."
  }

  assert {
    condition     = aws_cloudwatch_event_endpoint.this[0].name == "shop-dev-orders" && aws_cloudwatch_event_endpoint.this[0].description == "Two Regions." && [for bus in aws_cloudwatch_event_endpoint.this[0].event_bus : bus.event_bus_arn] == ["arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders", "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders"] && aws_cloudwatch_event_endpoint.this[0].replication_config[0].state == "ENABLED" && aws_cloudwatch_event_endpoint.this[0].routing_config[0].failover_config[0].primary[0].health_check == "arn:aws:route53:::healthcheck/11111111-1111-4111-8111-111111111111" && aws_cloudwatch_event_endpoint.this[0].routing_config[0].failover_config[0].secondary[0].route == "eu-west-1" && aws_cloudwatch_event_endpoint.this[0].role_arn == module.replication_role[0].arn && output.global_endpoint_id == "abcde.veo"
    error_message = "The endpoint must know both buses, the health check and the role."
  }

  assert {
    condition     = module.replication_role[0].name == "shop-dev-orders-rules-replication-us-east-1" && local.replication_role_name == "shop-dev-orders-rules-replication-us-east-1"
    error_message = "The role may pass on itself, so its name must be right."
  }

  assert {
    condition     = jsondecode(output.publisher_policy_json).Statement[0].Resource == ["arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders", "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders"]
    error_message = "A publisher needs both buses."
  }

  assert {
    condition     = toset(keys(aws_cloudwatch_log_delivery_source.this)) == toset(["ERROR", "INFO", "TRACE"]) && aws_cloudwatch_log_delivery_source.this["INFO"].log_type == "INFO_LOGS" && aws_cloudwatch_log_delivery_source.this["INFO"].name == "shop-dev-orders-rules-info" && aws_cloudwatch_log_delivery_source.this["INFO"].resource_arn == aws_cloudwatch_event_bus.this[0].arn && aws_cloudwatch_log_delivery_destination.this[0].delivery_destination_configuration[0].destination_resource_arn == module.log_group[0].arn && length(aws_cloudwatch_log_delivery.this) == 3 && aws_cloudwatch_log_delivery.this["TRACE"].delivery_source_name == "shop-dev-orders-rules-trace" && module.log_group[0].name == "/aws/vendedlogs/rules/shop-dev-orders/event-bus" && module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    error_message = "All three log types must reach the log group with your key."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.this["paid"].event_bus_name == "shop-dev-orders" && aws_cloudwatch_event_target.this["paid/flow"].event_bus_name == "shop-dev-orders" && output.bus_name == "shop-dev-orders" && output.bus_arn == aws_cloudwatch_event_bus.this[0].arn && local.rule_arn_prefix == "arn:aws:events:us-east-1:111122223333:rule/shop-dev-orders"
    error_message = "The rule must be on the new bus."
  }
}

run "classic_bus_small" {
  command   = apply
  state_key = "bus"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    rules       = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  assert {
    condition     = aws_cloudwatch_event_bus.this[0].name == "shop-dev-orders" && aws_cloudwatch_event_bus.this[0].log_config[0].level == "OFF" && aws_cloudwatch_event_bus.this[0].log_config[0].include_detail == "NONE" && length(aws_cloudwatch_event_bus.this[0].dead_letter_config) == 0 && length(aws_cloudwatch_event_bus_policy.this) == 0 && length(aws_cloudwatch_event_archive.this) == 0 && length(aws_cloudwatch_event_endpoint.this) == 0 && length(module.replication_role) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_log_delivery.this) == 0 && length(aws_cloudwatch_event_rule.this) == 1
    error_message = "The extras go, no other account has access, and the bus and the rule stay."
  }
}

run "log_level_error" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    bus_logs    = { create = true, level = "ERROR" }
  }

  assert {
    condition     = toset(keys(aws_cloudwatch_log_delivery_source.this)) == toset(["ERROR"]) && aws_cloudwatch_event_bus.this[0].log_config[0].level == "ERROR" && aws_cloudwatch_event_bus.this[0].log_config[0].include_detail == "NONE"
    error_message = "Only the log types of this level are delivered."
  }
}

run "log_level_info" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    bus_logs    = { create = true, level = "INFO" }
  }

  assert {
    condition     = toset(keys(aws_cloudwatch_log_delivery_source.this)) == toset(["ERROR", "INFO"]) && aws_cloudwatch_event_bus.this[0].log_config[0].level == "INFO" && aws_cloudwatch_event_bus.this[0].log_config[0].include_detail == "NONE"
    error_message = "Only the log types of this level are delivered."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption  = "aws_key"
    classic_bus = {}
    archives    = { all = {} }
    bus_logs    = { create = true }
  }

  assert {
    condition     = aws_cloudwatch_event_bus.this[0].kms_key_identifier == null && aws_cloudwatch_event_archive.this["all"].kms_key_identifier == null && length(data.aws_kms_key.this) == 0 && module.log_group[0].kms_key_arn == null
    error_message = "aws_key uses the key of AWS."
  }
}

run "archive_of_default_bus" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { all = {} }
  }

  assert {
    condition     = aws_cloudwatch_event_archive.this["all"].event_source_arn == "arn:aws:events:us-east-1:111122223333:event-bus/default" && aws_cloudwatch_event_archive.this["all"].kms_key_identifier == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && length(data.aws_kms_key.this) == 1 && length(aws_cloudwatch_event_bus.this) == 0
    error_message = "The default bus can have an archive with your key."
  }
}

run "partner_bus" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = { partner_event_source = "aws.partner/example.com/12345" }
    rules       = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  assert {
    condition     = aws_cloudwatch_event_bus.this[0].name == "aws.partner/example.com/12345" && aws_cloudwatch_event_bus.this[0].event_source_name == "aws.partner/example.com/12345" && local.rule_arn_prefix == "arn:aws:events:us-east-1:111122223333:rule/aws.partner/example.com/12345"
    error_message = "The bus of a partner has the name of its source."
  }
}

run "endpoint_without_replication" {
  command = apply

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1", replication = false }
  }

  assert {
    condition     = aws_cloudwatch_event_endpoint.this[0].replication_config[0].state == "DISABLED" && aws_cloudwatch_event_endpoint.this[0].role_arn == null && length(module.replication_role) == 0
    error_message = "Without replication no role is needed."
  }
}

run "own_roles" {
  command = apply

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    role            = { arn = "arn:aws:iam::111122223333:role/own-targets" }
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1", role = { arn = "arn:aws:iam::111122223333:role/own-replication" } }
    rules           = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { flow = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders" } } } }
  }

  assert {
    condition     = length(module.target_role) == 0 && length(module.replication_role) == 0 && aws_cloudwatch_event_target.this["paid/flow"].role_arn == "arn:aws:iam::111122223333:role/own-targets" && output.role_arn == "arn:aws:iam::111122223333:role/own-targets" && aws_cloudwatch_event_endpoint.this[0].role_arn == "arn:aws:iam::111122223333:role/own-replication"
    error_message = "Your own roles must be used, and none is created."
  }
}

run "extended_roles" {
  command = apply

  variables {
    kms_key_arn              = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    name                     = "a-very-long-name-for-orders-of-the-shop"
    classic_bus              = {}
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
    global_endpoint          = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-a-very-long-name-for-orders-of-the-shop", health_check_arn = "arn:aws:route53:::healthcheck/abc-1", managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"], permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary" }
    bus_logs                 = { create = true }
    rules                    = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { flow = { type = "step-functions", arn = "arn:aws:states:us-east-1:111122223333:stateMachine:orders" } } } }
  }

  assert {
    condition     = length(module.target_role[0].name) == 64 && length(module.replication_role[0].name) == 64 && module.replication_role[0].name == local.replication_role_name && length(aws_cloudwatch_log_delivery_source.this["ERROR"].name) <= 60
    error_message = "Long names must be shortened, and the roles accept your policies."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    rules = {
      other = { pattern = jsonencode({ source = ["shop.orders"] }) }
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          queue = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" } }
        }
      }
    }
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["paid_failed_invocations", "paid_dead_letter_messages", "paid_lost_events", "other_failed_invocations"])
    error_message = "Alarms for a dead-letter queue exist only with a queue, and invocations only with a threshold."
  }

  assert {
    condition     = local.alarms["paid_failed_invocations"].metric_name == "FailedInvocations" && local.alarms["paid_dead_letter_messages"].metric_name == "InvocationsSentToDlq" && local.alarms["paid_lost_events"].metric_name == "InvocationsFailedToBeSentToDlq" && alltrue([for alarm in values(local.alarms) : alarm.threshold == 0 && alarm.namespace == "AWS/Events" && alarm.statistic == "Sum" && alarm.treat_missing_data == "notBreaching"]) && local.alarms["paid_lost_events"].dimensions == { RuleName = "shop-dev-orders-paid" }
    error_message = "Each alarm must watch its own rule on the default bus."
  }
}

run "alarms_changed" {
  command   = apply
  state_key = "alarms"

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    rules = {
      other = { pattern = jsonencode({ source = ["shop.orders"] }) }
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          queue = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" } }
        }
      }
    }
    alarms = { create = true, disabled = ["paid_lost_events", "other_invocations"], thresholds = { paid_failed_invocations = 5, paid_invocations = 1000, other_invocations = 10 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["paid_failed_invocations", "paid_dead_letter_messages", "paid_invocations", "other_failed_invocations"]) && local.alarms["paid_failed_invocations"].threshold == 5 && local.alarms["paid_invocations"].threshold == 1000 && local.alarms["paid_invocations"].metric_name == "Invocations" && local.alarms["paid_invocations"].dimensions == { EventBusName = "shop-dev-orders", RuleName = "shop-dev-orders-paid" }
    error_message = "disabled wins over thresholds, and a classic bus is part of the dimensions."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  variables {
    rules = {
      other = { pattern = jsonencode({ source = ["shop.orders"] }) }
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          queue = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" } }
        }
      }
    }
    alarms = { create = false, thresholds = { paid_invocations = 1000 } }
  }

  assert {
    condition     = length(output.alarm_arns) == 0
    error_message = "create = false turns all alarms off."
  }
}

run "china" {
  command = plan

  variables {
    rules = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { stream = { type = "kinesis", arn = "arn:aws-cn:kinesis:cn-north-1:111122223333:stream/orders", kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111" } } } }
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
    target = module.target_role[0].data.aws_partition.current
    values = { partition = "aws-cn" }
  }

  assert {
    condition     = output.bus_arn == "arn:aws-cn:events:cn-north-1:111122223333:event-bus/default" && local.rule_arn_prefix == "arn:aws-cn:events:cn-north-1:111122223333:rule" && contains(local.target_statements.UseKeys.conditions[0].values, "kinesis.*.amazonaws.com.cn")
    error_message = "ARNs must have the partition of China."
  }
}

run "limits" {
  command = plan

  variables {
    application = "a"
    name        = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
    rules       = { a = { pattern = jsonencode({ source = ["sssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssss"] }), targets = { txxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:q", retry = { max_age_seconds = 86400, max_attempts = 185 } } } } }
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.this["a"].name) == 64 && length(var.rules["a"].pattern) <= 4096
    error_message = "The longest accepted values must work."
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
    name = "orders-"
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
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:alias/orders"
    archives    = { all = {} }
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_missing" {
  command = plan

  variables {
    classic_bus = {}
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_not_used" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_kms_key_with_aws_key" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    encryption  = "aws_key"
    classic_bus = {}
  }

  expect_failures = [var.kms_key_arn]
}

run "wrong_bus_name" {
  command = plan

  variables {
    bus_name = "arn:aws:events:us-east-1:111122223333:event-bus/x"
  }

  expect_failures = [var.bus_name]
}

run "wrong_bus_name_twice" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    bus_name    = "other"
    classic_bus = {}
  }

  expect_failures = [var.bus_name]
}

run "wrong_bus_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = { description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" }
  }

  expect_failures = [var.classic_bus]
}

run "wrong_bus_queue_fifo" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = { dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq.fifo" } }
  }

  expect_failures = [var.classic_bus]
}

run "wrong_bus_queue_aws_key" {
  command = plan

  variables {
    encryption  = "aws_key"
    classic_bus = { dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq" } }
  }

  expect_failures = [var.classic_bus]
}

run "wrong_partner_source" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = { partner_event_source = "example.com" }
  }

  expect_failures = [var.classic_bus]
}

run "wrong_publishers_default_bus" {
  command = plan

  variables {
    publishers = { A = { arn = "arn:aws:iam::444455556666:root" } }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_label" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { a-b = { arn = "arn:aws:iam::444455556666:root" } }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_nobody" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { A = {} }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_both" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { A = { arn = "arn:aws:iam::444455556666:root", organization_id = "o-a1b2c3d4e5" } }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_star" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { A = { arn = "*" } }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_organization" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { A = { organization_id = "o-1" } }
  }

  expect_failures = [var.publishers]
}

run "wrong_publishers_source" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { A = { arn = "arn:aws:iam::444455556666:root", sources = ["aws.ec2"] } }
  }

  expect_failures = [var.publishers]
}

run "wrong_archives_label" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { A = {} }
  }

  expect_failures = [var.archives]
}

run "wrong_archives_null" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { a = null }
  }

  expect_failures = [var.archives]
}

run "wrong_archives_long" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = {} }
  }

  expect_failures = [var.archives]
}

run "wrong_archives_description" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { a = { description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" } }
  }

  expect_failures = [var.archives]
}

run "wrong_archives_pattern" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { a = { pattern = "source" } }
  }

  expect_failures = [var.archives]
}

run "wrong_archives_days" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    archives    = { a = { retention_days = -1 } }
  }

  expect_failures = [var.archives]
}

run "wrong_endpoint_new_bus" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/orders/abc", health_check_arn = "arn:aws:route53:::healthcheck/abc-1" }
  }

  expect_failures = [var.global_endpoint]
}

run "wrong_endpoint_health_check" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "abc" }
  }

  expect_failures = [var.global_endpoint]
}

run "wrong_endpoint_description" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1", description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" }
  }

  expect_failures = [var.global_endpoint]
}

run "wrong_endpoint_role" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1", role = { arn = "arn:aws:iam::111122223333:role/own" }, managed_policy_arns = ["arn:aws:iam::111122223333:policy/more"] }
  }

  expect_failures = [var.global_endpoint]
}

run "wrong_endpoint_same_region" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:us-east-1:111122223333:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1" }
  }

  expect_failures = [aws_cloudwatch_event_endpoint.this]
}

run "wrong_endpoint_other_name" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:111122223333:event-bus/other", health_check_arn = "arn:aws:route53:::healthcheck/abc-1" }
  }

  expect_failures = [aws_cloudwatch_event_endpoint.this]
}

run "wrong_endpoint_other_account" {
  command = plan

  variables {
    kms_key_arn     = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus     = {}
    global_endpoint = { secondary_bus_arn = "arn:aws:events:eu-west-1:444455556666:event-bus/shop-dev-orders", health_check_arn = "arn:aws:route53:::healthcheck/abc-1" }
  }

  expect_failures = [aws_cloudwatch_event_endpoint.this]
}

run "wrong_address_label" {
  command = plan

  variables {
    api_destinations = { Crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_connection" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "crm", url = "https://crm.example.com" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_http" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "http://crm.example.com" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_login" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://me:word@crm.example.com" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_method" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com", method = "CONNECT" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_rate" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com", calls_per_second = 0 } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_description" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com", description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" } }
  }

  expect_failures = [var.api_destinations]
}

run "wrong_address_region" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:eu-west-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com" } }
  }

  expect_failures = [aws_cloudwatch_event_api_destination.this]
}

run "wrong_rule_label" {
  command = plan

  variables {
    rules = { Paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_null" {
  command = plan

  variables {
    rules = { paid = null }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_long" {
  command = plan

  variables {
    rules = { aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa = { pattern = jsonencode({ source = ["shop.orders"] }) } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_without_pattern" {
  command = plan

  variables {
    rules = { nightly = { description = "No pattern and no schedule" } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_schedule" {
  command = plan

  variables {
    rules = { nightly = { pattern = "rate(1 day)" } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_empty_pattern" {
  command = plan

  variables {
    rules = { paid = { pattern = "{}" } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_long_pattern" {
  command = plan

  variables {
    rules = { paid = { pattern = jsonencode({ source = ["ssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssssss"] }) } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_pattern_field" {
  command = plan

  variables {
    rules = { paid = { pattern = jsonencode({ detail_type = ["Paid"] }) } }
  }

  expect_failures = [var.rules]
}

run "wrong_rule_description" {
  command = plan

  variables {
    rules = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), description = "ddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd" } }
  }

  expect_failures = [var.rules]
}

run "wrong_read_only_partner" {
  command = plan

  variables {
    bus_name = "aws.partner/example.com/1"
    rules    = { paid = { pattern = jsonencode({ source = ["shop.orders"] }), read_only_events = true } }
  }

  expect_failures = [var.rules]
}

run "wrong_six_targets" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t0 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
          t1 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
          t2 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
          t3 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
          t4 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
          t5 = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_label" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          T = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_null" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = null
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_type" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "incident-manager", arn = "arn:aws:ssm-incidents::111122223333:response-plan/x" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_no_arn" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_unknown_address" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "api-destination", api_destination = "crm" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_arn" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sns:us-east-1:111122223333:orders" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_fifo_topic" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sns", arn = "arn:aws:sns:us-east-1:111122223333:orders.fifo" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_two_arns" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com/events/*", method = "PUT", calls_per_second = 5, description = "CRM." } }
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "api-destination", api_destination = "crm", arn = "arn:aws:events:us-east-1:111122223333:api-destination/other/11111111-1111-4111-8111-111111111111" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_address_type" {
  command = plan

  variables {
    api_destinations = { crm = { connection_arn = "arn:aws:events:us-east-1:111122223333:connection/crm/11111111-1111-4111-8111-111111111111", url = "https://crm.example.com/events/*", method = "PUT", calls_per_second = 5, description = "CRM." } }
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", api_destination = "crm" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_two_inputs" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input = "{}", input_path = "$.detail" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_input" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input = "text" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_input_long" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input = jsonencode("xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx") }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_input_path" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input_path = "detail" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_template_empty" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input_transformer = { template = "" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_path_name" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input_transformer = { paths = { AWSx = "$.id" }, template = "<AWSx>" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_path_value" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", input_transformer = { paths = { x = "id" }, template = "<x>" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_log_input" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "log-group", arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/events/x", input_path = "$.detail" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_log_role" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "log-group", arn = "arn:aws:logs:us-east-1:111122223333:log-group:/aws/events/x", use_role = true }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_document_path" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "run-command", arn = "arn:aws:ssm:us-east-1:111122223333:document/x", input_path = "$.detail", run_command = { instance_ids = ["i-0123456789abcdef0"] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_retry_age" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", retry = { max_age_seconds = 59 } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_retry_attempts" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", retry = { max_attempts = 186 } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_queue_fifo" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:us-east-1:111122223333:orders-dlq.fifo" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_key_without_role" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_key_alias" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/x", kms_key_arn = "alias/x" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_pass_role_type" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", pass_role_arns = ["arn:aws:iam::111122223333:role/x"] }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_pass_role_arn" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ssm-automation", arn = "arn:aws:ssm:us-east-1:111122223333:automation-definition/x", pass_role_arns = ["x"] }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_foreign_settings" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", kinesis = { partition_key_path = "$.id" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_settings_missing" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/x" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_fifo_group" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders.fifo" }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_group_long" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", sqs = { message_group_id = "ggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggggg" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_partition_key" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "kinesis", arn = "arn:aws:kinesis:us-east-1:111122223333:stream/x", kinesis = { partition_key_path = "id" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_login_header" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "api-gateway", arn = "arn:aws:execute-api:us-east-1:111122223333:a1/prod/GET/x", http = { headers = { x-api-key = "$.detail.key" } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_host_header" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "api-gateway", arn = "arn:aws:execute-api:us-east-1:111122223333:a1/prod/GET/x", http = { headers = { Host = "x" } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_empty_path_value" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "api-gateway", arn = "arn:aws:execute-api:us-east-1:111122223333:a1/prod/GET/x", http = { path_values = [" "] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_job_definition" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/x", batch = { job_definition_arn = "x", job_name = "x" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_job_name" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/x", batch = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/x", job_name = "a b" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_array_size" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/x", batch = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/x", job_name = "x", array_size = 1 } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_job_attempts" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "batch", arn = "arn:aws:batch:us-east-1:111122223333:job-queue/x", batch = { job_definition_arn = "arn:aws:batch:us-east-1:111122223333:job-definition/x", job_name = "x", attempts = 11 } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_task_definition" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "x" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_task_count" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", task_count = 0 } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_launch_type" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "LAMBDA" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_launch_type_and_providers" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "EC2", capacity_providers = { spot = {} } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_fargate_network" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "FARGATE" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_two_bases" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", capacity_providers = { a = { base = 1 }, b = { base = 1 } } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_subnets" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", network = { subnet_ids = [] } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_public_ip" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "EC2", network = { subnet_ids = ["subnet-1a"], assign_public_ip = true } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_platform_version" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", platform_version = "1.4.0" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_constraint" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", placement_constraints = [{ type = "memberOf" }] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_strategy" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", placement_strategies = [{ type = "spread" }] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_fargate_strategy" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "ecs", arn = "arn:aws:ecs:us-east-1:111122223333:cluster/x", ecs = { task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/orders", launch_type = "FARGATE", network = { subnet_ids = ["subnet-1a"] }, placement_strategies = [{ type = "random" }] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_no_nodes" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "run-command", arn = "arn:aws:ssm:us-east-1:111122223333:document/x", run_command = {} }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_nodes_and_tags" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "run-command", arn = "arn:aws:ssm:us-east-1:111122223333:document/x", run_command = { instance_ids = ["i-0123456789abcdef0"], instance_tags = { Role = ["web"] } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_node_id" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "run-command", arn = "arn:aws:ssm:us-east-1:111122223333:document/x", run_command = { instance_ids = ["web-1"] } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_sql_login" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "redshift", arn = "arn:aws:redshift:us-east-1:111122223333:cluster:x", redshift = { database = "x", sql = "select 1;" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_sql_two_logins" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "redshift", arn = "arn:aws:redshift:us-east-1:111122223333:cluster:x", redshift = { database = "x", sql = "select 1;", db_user = "x", secret_arn = "arn:aws:secretsmanager:us-east-1:111122223333:secret:x" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_sql_serverless_user" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "redshift", arn = "arn:aws:redshift-serverless:us-east-1:111122223333:workgroup/x", redshift = { database = "x", sql = "select 1;", db_user = "x" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_parameter" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sagemaker-pipeline", arn = "arn:aws:sagemaker:us-east-1:111122223333:pipeline/x", sagemaker = { parameters = { "a b" = "x" } } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_target_query" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "appsync", arn = "arn:aws:appsync:us-east-1:111122223333:endpoints/graphql-api/x", appsync = { api_arn = "arn:aws:appsync:us-east-1:111122223333:apis/x1", mutation = "query Q { x }" } }
        }
      }
    }
  }

  expect_failures = [var.rules]
}

run "wrong_other_account" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:444455556666:orders" }
        }
      }
    }
  }

  expect_failures = [aws_cloudwatch_event_target.this]
}

run "wrong_other_account_type" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "step-functions", arn = "arn:aws:states:us-east-1:444455556666:stateMachine:orders" }
        }
      }
    }
  }

  expect_failures = [aws_cloudwatch_event_target.this]
}

run "wrong_other_region" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:eu-west-1:111122223333:orders" }
        }
      }
    }
  }

  expect_failures = [aws_cloudwatch_event_target.this]
}

run "wrong_other_region_new_bus" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "event-bus", arn = "arn:aws:events:eu-west-1:111122223333:event-busv2/orders/abc" }
        }
      }
    }
  }

  expect_failures = [aws_cloudwatch_event_target.this]
}

run "wrong_queue_region" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "sqs", arn = "arn:aws:sqs:us-east-1:111122223333:orders", dead_letter_queue = { arn = "arn:aws:sqs:eu-west-1:111122223333:orders-dlq" } }
        }
      }
    }
  }

  expect_failures = [aws_cloudwatch_event_target.this]
}

run "wrong_function_account" {
  command = plan

  variables {
    rules = {
      paid = {
        pattern = jsonencode({ source = ["shop.orders"] })
        targets = {
          t = { type = "lambda", arn = "arn:aws:lambda:us-east-1:444455556666:function:orders" }
        }
      }
    }
  }

  expect_failures = [aws_lambda_permission.this]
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
    role                     = { arn = "arn:aws:iam::111122223333:role/x" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/x"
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

run "function_permissions" {
  command = apply

  variables {
    name = "nnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnnn"
    rules = {
      a   = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { b-c = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:x" }, tttttttttttttttttttttttttttttttttttttttttttttttttttttttttttttttt = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:x" } } }
      a-b = { pattern = jsonencode({ source = ["shop.orders"] }), targets = { c = { type = "lambda", arn = "arn:aws:lambda:us-east-1:111122223333:function:x" } } }
    }
  }

  assert {
    condition     = length(distinct([for permission in values(aws_lambda_permission.this) : permission.statement_id])) == 3 && alltrue([for permission in values(aws_lambda_permission.this) : length(permission.statement_id) <= 100])
    error_message = "Each permission on a function needs its own ID of at most 100 characters."
  }
}

run "wrong_logs_default_bus" {
  command = plan

  variables {
    bus_logs = { create = true }
  }

  expect_failures = [var.bus_logs]
}

run "wrong_logs_level" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    bus_logs    = { create = true, level = "OFF" }
  }

  expect_failures = [var.bus_logs]
}

run "wrong_logs_days" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    bus_logs    = { create = true, retention_in_days = 2 }
  }

  expect_failures = [var.bus_logs]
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
    rules  = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
    alarms = { disabled = ["paid_dead_letter_messages"] }
  }

  expect_failures = [var.alarms]
}

run "wrong_alarm_threshold" {
  command = plan

  variables {
    rules  = { paid = { pattern = jsonencode({ source = ["shop.orders"] }) } }
    alarms = { thresholds = { paid_invocations = -1 } }
  }

  expect_failures = [var.alarms]
}

run "wrong_policy_size" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
    publishers  = { for index in range(80) : "Account${index}" => { arn = "arn:aws:iam::${100000000000 + index}:root" } }
  }

  expect_failures = [aws_cloudwatch_event_bus_policy.this]
}

run "key_disabled" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Disabled", enabled = false, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_aws" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "AWS", key_spec = "SYMMETRIC_DEFAULT", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_spec" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "RSA_2048", key_usage = "ENCRYPT_DECRYPT", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_usage" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
  }

  override_data {
    target = data.aws_kms_key.this[0]
    values = { key_state = "Enabled", enabled = true, key_manager = "CUSTOMER", key_spec = "SYMMETRIC_DEFAULT", key_usage = "SIGN_VERIFY", aws_account_id = "111122223333" }
  }

  expect_failures = [data.aws_kms_key.this]
}

run "key_account" {
  command = plan

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    classic_bus = {}
  }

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
    classic_bus = {}
  }

  expect_failures = [data.aws_kms_key.this]
}
