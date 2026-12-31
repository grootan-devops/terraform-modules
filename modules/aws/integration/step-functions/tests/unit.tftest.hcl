variables {
  application = "shop"
  environment = "dev"
  name        = "flow"
  kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  definition  = "{\"StartAt\":\"Done\",\"States\":{\"Done\":{\"Type\":\"Succeed\"}}}"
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
      arn            = "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }

  mock_resource "aws_sfn_state_machine" {
    defaults = {
      id                        = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"
      arn                       = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"
      state_machine_version_arn = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:4"
    }
  }

  mock_resource "aws_sfn_alias" {
    defaults = { arn = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:live" }
  }

  mock_resource "aws_sfn_activity" {
    defaults = { arn = "arn:aws:states:us-east-1:111122223333:activity:shop-dev-flow-check" }
  }

  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::111122223333:role/mocked" }
  }

  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:111122223333:log-group:mocked" }
  }

  mock_resource "aws_cloudwatch_metric_alarm" {
    defaults = { arn = "arn:aws:cloudwatch:us-east-1:111122223333:alarm:mocked" }
  }
}

mock_provider "aws" {
  alias = "china"

  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }

  mock_data "aws_partition" {
    defaults = { partition = "aws-cn", dns_suffix = "amazonaws.com.cn" }
  }

  mock_data "aws_region" {
    defaults = { region = "cn-north-1" }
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
    defaults = { arn = "arn:aws-cn:iam::111122223333:role/mocked" }
  }
}

run "defaults" {
  command = apply

  assert {
    condition     = aws_sfn_state_machine.this.name == "shop-dev-flow" && aws_sfn_state_machine.this.type == "STANDARD" && aws_sfn_state_machine.this.definition == var.definition && !aws_sfn_state_machine.this.publish && aws_sfn_state_machine.this.role_arn == "arn:aws:iam::111122223333:role/mocked"
    error_message = "A Standard state machine with the rendered name, the definition, the role of the module and no version."
  }

  assert {
    condition     = aws_sfn_state_machine.this.encryption_configuration[0].type == "CUSTOMER_MANAGED_KMS_KEY" && aws_sfn_state_machine.this.encryption_configuration[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_sfn_state_machine.this.encryption_configuration[0].kms_data_key_reuse_period_seconds == 300
    error_message = "Your key must encrypt the state machine, and AWS uses a data key for 300 seconds."
  }

  assert {
    condition     = aws_sfn_state_machine.this.logging_configuration[0].level == "OFF" && !aws_sfn_state_machine.this.logging_configuration[0].include_execution_data && aws_sfn_state_machine.this.logging_configuration[0].log_destination == null && !aws_sfn_state_machine.this.tracing_configuration[0].enabled
    error_message = "Logs and traces are off, and AWS is told so."
  }

  assert {
    condition     = aws_sfn_state_machine.this.tags == tomap({ Application = "shop", Environment = "dev", Name = "shop-dev-flow", ManagedBy = "Terraform" })
    error_message = "The state machine must have the governance tags."
  }

  assert {
    condition     = length(aws_sfn_alias.this) == 0 && length(aws_sfn_activity.this) == 0 && length(terraform_data.activity_encryption) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "No alias, activity, log group, alert or alarm by default."
  }

  assert {
    condition     = module.role[0].name == "shop-dev-flow-step-functions-workflow-us-east-1" && toset(keys(local.role_policies["run-workflow"])) == toset(["UseKeyForExecutions"]) && length(local.role_policies["use-resources"]) == 0 && length(local.role_policies["own-statements"]) == 0
    error_message = "The role may only use the key: no other right without an input."
  }

  assert {
    condition     = local.role_policies["run-workflow"]["UseKeyForExecutions"].actions == ["kms:Decrypt", "kms:GenerateDataKey"] && local.role_policies["run-workflow"]["UseKeyForExecutions"].resources == ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] && local.role_policies["run-workflow"]["UseKeyForExecutions"].conditions[0].variable == "kms:EncryptionContext:aws:states:stateMachineArn" && local.role_policies["run-workflow"]["UseKeyForExecutions"].conditions[0].values == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"]
    error_message = "The role uses the key only for this state machine."
  }

  assert {
    condition     = module.role[0].id != null && local.state_machine_arn == "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"
    error_message = "The role trusts only this workflow, by an ARN that is known before the workflow exists."
  }

  assert {
    condition     = output.id == "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow" && output.arn == output.id && output.role_arn == "arn:aws:iam::111122223333:role/mocked" && length(output.alias_arns) == 0 && output.version_arn == null && length(output.activity_arns) == 0 && output.worker_policy_json == null && output.log_group_arn == null
    error_message = "The outputs must name the state machine and its role, and nothing else."
  }

  assert {
    condition     = jsondecode(output.start_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "StartWorkflow", Effect = "Allow", Action = ["states:StartExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"] }] }
    error_message = "The policy starts only this workflow."
  }
}

run "nulls" {
  command = apply

  variables {
    tags                              = null
    type                              = null
    encryption                        = null
    kms_data_key_reuse_period_seconds = null
    access                            = null
    policy_statements                 = null
    managed_policy_arns               = null
    permissions_boundary_arn          = null
    role                              = null
    publish_versions                  = null
    aliases                           = null
    activities                        = null
    execution_logs                    = null
    tracing_enabled                   = null
    alarms                            = null
    alerts                            = null
  }

  assert {
    condition     = aws_sfn_state_machine.this.type == "STANDARD" && !aws_sfn_state_machine.this.publish && length(module.role) == 1 && length(aws_sfn_alias.this) == 0 && length(aws_sfn_activity.this) == 0 && length(module.log_group) == 0 && length(aws_cloudwatch_event_rule.alert) == 0 && length(output.alarm_arns) == 0
    error_message = "null must be the same as not set."
  }
}

run "null_fields" {
  command = apply

  variables {
    access         = { functions = null, state_machines = null, queues = null, topics = null, tables = null, event_buses = null, ecs_tasks = null, http_endpoints = null, assume_roles = null, kms_keys = null, distributed_map = null }
    aliases        = { live = { description = null, version = null, percent = null, other_version = null } }
    execution_logs = { create = true, level = null, include_data = null, retention_in_days = null }
    alarms         = { create = null, sns_topic_arn = null, disabled = null, thresholds = null }
    alerts         = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = null, enabled = null } }
  }

  assert {
    condition     = length(local.role_policies["use-resources"]) == 0 && aws_sfn_alias.this["live"].routing_configuration[0].weight == 100 && aws_sfn_state_machine.this.logging_configuration[0].level == "ALL" && !aws_sfn_state_machine.this.logging_configuration[0].include_execution_data && length(output.alarm_arns) == 0 && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED"
    error_message = "null fields must use the defaults."
  }
}

run "aws_key" {
  command = apply

  variables {
    encryption     = "aws_key"
    kms_key_arn    = null
    activities     = ["check"]
    execution_logs = { create = true }
  }

  assert {
    condition     = aws_sfn_state_machine.this.encryption_configuration[0].type == "AWS_OWNED_KEY" && aws_sfn_state_machine.this.encryption_configuration[0].kms_key_id == null && aws_sfn_state_machine.this.encryption_configuration[0].kms_data_key_reuse_period_seconds == null && aws_sfn_activity.this["check"].encryption_configuration[0].type == "AWS_OWNED_KEY" && length(data.aws_kms_key.this) == 0
    error_message = "aws_key uses the key of AWS, and AWS is told so."
  }

  assert {
    condition     = toset(keys(local.role_policies["run-workflow"])) == toset(["DeliverLogs"]) && toset([for statement in jsondecode(output.worker_policy_json).Statement : statement.Sid]) == toset(["AnswerTasks", "TakeTasks"])
    error_message = "Without a key of yours nobody needs a right on one."
  }
}

run "no_rights_at_all" {
  command = apply

  variables {
    encryption  = "aws_key"
    kms_key_arn = null
  }

  assert {
    condition     = alltrue([for statements in values(local.role_policies) : length(statements) == 0]) && length(module.role) == 1
    error_message = "A workflow that calls nothing gets a role without any right."
  }
}

run "access" {
  command   = apply
  state_key = "access"

  variables {
    managed_policy_arns      = ["arn:aws:iam::111122223333:policy/more"]
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"

    access = {
      functions       = ["arn:aws:lambda:us-east-1:111122223333:function:a", "arn:aws:lambda:us-east-1:111122223333:function:b:live"]
      state_machines  = ["arn:aws:states:us-east-1:111122223333:stateMachine:child", "arn:aws:states:us-east-1:111122223333:stateMachine:other:live"]
      queues          = ["arn:aws:sqs:us-east-1:111122223333:q.fifo"]
      topics          = ["arn:aws:sns:us-east-1:111122223333:t"]
      tables          = ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]
      event_buses     = ["arn:aws:events:us-east-1:111122223333:event-bus/default"]
      assume_roles    = ["arn:aws:iam::444455556666:role/partner"]
      kms_keys        = ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]
      distributed_map = true

      ecs_tasks = [
        { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/main", task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/job", role_arns = ["arn:aws:iam::111122223333:role/task"] },
        { cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/other", task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/job:7" },
      ]

      http_endpoints = {
        Payments = { url = "https://api.example.com/payments/*", methods = ["GET", "POST"], connection_arn = "arn:aws:events:us-east-1:111122223333:connection/pay/11111111-1111-4111-8111-111111111111" }
        Rates    = { url = "https://rates.example.com/today", connection_arn = "arn:aws:events:us-east-1:111122223333:connection/rates/22222222-2222-4222-8222-222222222222" }
      }
    }

    policy_statements = {
      Reports = { actions = ["glue:StartJobRun"], resources = ["arn:aws:glue:us-east-1:111122223333:job/r"], conditions = [{ test = "StringEquals", variable = "aws:ResourceAccount", values = ["111122223333"] }] }
      NoDrop  = { effect = "Deny", actions = ["glue:Delete*"], resources = ["*"] }
    }
  }

  assert {
    condition = { for sid, statement in local.role_policies["use-resources"] : sid => jsonencode([statement.actions, statement.resources]) if !contains(["CallHttpPayments", "CallHttpRates"], sid) } == {
      InvokeFunctions       = jsonencode([["lambda:InvokeFunction"], ["arn:aws:lambda:us-east-1:111122223333:function:a", "arn:aws:lambda:us-east-1:111122223333:function:a:*", "arn:aws:lambda:us-east-1:111122223333:function:b:live"]])
      StartStateMachines    = jsonencode([["states:StartExecution", "states:StartSyncExecution"], ["arn:aws:states:us-east-1:111122223333:stateMachine:child", "arn:aws:states:us-east-1:111122223333:stateMachine:other"]])
      FollowStateMachines   = jsonencode([["states:DescribeExecution", "states:StopExecution"], ["arn:aws:states:us-east-1:111122223333:execution:child:*", "arn:aws:states:us-east-1:111122223333:execution:other:*"]])
      WaitForJobs           = jsonencode([["events:DescribeRule", "events:PutRule", "events:PutTargets"], ["arn:aws:events:us-east-1:111122223333:rule/StepFunctionsGetEventsForStepFunctionsExecutionRule", "arn:aws:events:us-east-1:111122223333:rule/StepFunctionsGetEventsForECSTaskRule"]])
      SendToQueues          = jsonencode([["sqs:SendMessage"], ["arn:aws:sqs:us-east-1:111122223333:q.fifo"]])
      PublishToTopics       = jsonencode([["sns:Publish"], ["arn:aws:sns:us-east-1:111122223333:t"]])
      UseTables             = jsonencode([["dynamodb:DeleteItem", "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"], ["arn:aws:dynamodb:us-east-1:111122223333:table/orders"]])
      PutEvents             = jsonencode([["events:PutEvents"], ["arn:aws:events:us-east-1:111122223333:event-bus/default"]])
      AssumeRoles           = jsonencode([["sts:AssumeRole"], ["arn:aws:iam::444455556666:role/partner"]])
      UseKeysOfTargets      = jsonencode([["kms:Decrypt", "kms:GenerateDataKey"], ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"]])
      ReadConnections       = jsonencode([["events:RetrieveConnectionCredentials"], ["arn:aws:events:us-east-1:111122223333:connection/pay/11111111-1111-4111-8111-111111111111", "arn:aws:events:us-east-1:111122223333:connection/rates/22222222-2222-4222-8222-222222222222"]])
      ReadConnectionSecrets = jsonencode([["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"], ["arn:aws:secretsmanager:us-east-1:111122223333:secret:events!connection/*"]])
      RunEcsTask0           = jsonencode([["ecs:RunTask"], ["arn:aws:ecs:us-east-1:111122223333:task-definition/job:*"]])
      RunEcsTask1           = jsonencode([["ecs:RunTask"], ["arn:aws:ecs:us-east-1:111122223333:task-definition/job:7"]])
      FollowEcsTask0        = jsonencode([["ecs:DescribeTasks", "ecs:StopTask"], ["arn:aws:ecs:us-east-1:111122223333:task/main/*"]])
      FollowEcsTask1        = jsonencode([["ecs:DescribeTasks", "ecs:StopTask"], ["arn:aws:ecs:us-east-1:111122223333:task/other/*"]])
      PassEcsRoles0         = jsonencode([["iam:PassRole"], ["arn:aws:iam::111122223333:role/task"]])
    }
    error_message = "Each entry gets exactly the rights that AWS asks for."
  }

  assert {
    condition     = local.role_policies["use-resources"]["RunEcsTask0"].conditions[0].variable == "ecs:cluster" && local.role_policies["use-resources"]["RunEcsTask0"].conditions[0].values == ["arn:aws:ecs:us-east-1:111122223333:cluster/main"] && local.role_policies["use-resources"]["PassEcsRoles0"].conditions[0].variable == "iam:PassedToService" && local.role_policies["use-resources"]["PassEcsRoles0"].conditions[0].values == ["ecs-tasks.amazonaws.com"]
    error_message = "Tasks run only in their cluster, and roles go only to ECS tasks."
  }

  assert {
    condition     = local.role_policies["use-resources"]["CallHttpPayments"].resources == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"] && { for condition in local.role_policies["use-resources"]["CallHttpPayments"].conditions : condition.variable => tolist(condition.values) } == { "states:HTTPEndpoint" = tolist(["https://api.example.com/payments/*"]), "states:HTTPMethod" = tolist(["GET", "POST"]) } && { for condition in local.role_policies["use-resources"]["CallHttpRates"].conditions : condition.variable => tolist(condition.values) } == { "states:HTTPEndpoint" = tolist(["https://rates.example.com/today"]), "states:HTTPMethod" = tolist(["GET"]) }
    error_message = "HTTP calls are limited to the address and the methods."
  }

  assert {
    condition = { for sid, statement in local.role_policies["run-workflow"] : sid => jsonencode([statement.actions, statement.resources]) if sid != "UseKeyForExecutions" } == {
      StartMapRuns   = jsonencode([["states:StartExecution"], ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"]])
      FollowMapRuns  = jsonencode([["states:DescribeExecution"], ["arn:aws:states:us-east-1:111122223333:execution:shop-dev-flow:*", "arn:aws:states:us-east-1:111122223333:execution:shop-dev-flow/*:*"]])
      RedriveMapRuns = jsonencode([["states:RedriveExecution"], ["arn:aws:states:us-east-1:111122223333:execution:shop-dev-flow/*:*"]])
    }
    error_message = "A distributed Map starts and follows only its own workflow."
  }

  assert {
    condition     = local.role_policies["own-statements"]["Reports"].actions == tolist(["glue:StartJobRun"]) && local.role_policies["own-statements"]["Reports"].conditions[0].variable == "aws:ResourceAccount" && local.role_policies["own-statements"]["NoDrop"].effect == "Deny"
    error_message = "Own statements must reach the role unchanged."
  }
}

run "new_key" {
  command = apply

  variables {
    kms_key_arn = "arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"
    access      = { kms_keys = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"] }
    aliases     = { live = { version = 1 } }
  }

  assert {
    condition     = local.role_policies["run-workflow"]["UseKeyForExecutions"].resources == ["arn:aws:kms:us-east-1:111122223333:key/22222222-2222-4222-8222-222222222222"] && local.role_policies["use-resources"]["UseKeysOfTargets"].resources == tolist(["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"]) && length(local.role_policies["use-resources"]["UseKeysOfTargets"].conditions) == 0
    error_message = "With the old key in kms_keys, running executions and old versions can still use it."
  }
}

run "access_off" {
  command   = apply
  state_key = "access"

  assert {
    condition     = length(local.role_policies["use-resources"]) == 0 && length(local.role_policies["own-statements"]) == 0 && aws_sfn_state_machine.this.name == "shop-dev-flow"
    error_message = "Without access the rights go, and the workflow stays."
  }
}

run "express" {
  command = apply

  variables {
    type   = "EXPRESS"
    alarms = { create = true, thresholds = { slow = 30 } }

    access = {
      state_machines = ["arn:aws:states:us-east-1:111122223333:stateMachine:child"]
      ecs_tasks      = [{ cluster_arn = "arn:aws:ecs:us-east-1:111122223333:cluster/main", task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/job:*" }]
    }
  }

  assert {
    condition     = aws_sfn_state_machine.this.type == "EXPRESS" && toset(keys(local.role_policies["use-resources"])) == toset(["RunEcsTask0", "StartStateMachines"])
    error_message = "An Express workflow cannot wait for a job, so it gets no right for it."
  }

  assert {
    condition     = jsondecode(output.start_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "StartWorkflow", Effect = "Allow", Action = ["states:StartExecution", "states:StartSyncExecution"], Resource = ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"] }, { Sid = "ReadResultOfSyncStart", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:aws:states:stateMachineArn" = ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"] } } }] }
    error_message = "Express can also be started and waited for, which needs the key."
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["failed", "slow", "timed_out"])
    error_message = "AWS does not throttle state changes of Express."
  }
}

run "own_role" {
  command = apply

  variables {
    role           = { arn = "arn:aws:iam::111122223333:role/path/mine" }
    execution_logs = { create = true }
  }

  assert {
    condition     = length(module.role) == 0 && aws_sfn_state_machine.this.role_arn == "arn:aws:iam::111122223333:role/path/mine" && output.role_arn == "arn:aws:iam::111122223333:role/path/mine"
    error_message = "With an own role the module makes none."
  }
}

run "aliases" {
  command   = apply
  state_key = "aliases"

  variables {
    aliases = {
      live   = { description = "Shop", percent = 10, other_version = 3 }
      newest = {}
      fixed  = { version = 2 }
      both   = { version = 2, percent = 99, other_version = 1 }
    }
  }

  assert {
    condition     = aws_sfn_state_machine.this.publish && output.version_arn == "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:4" && toset(keys(output.alias_arns)) == toset(["both", "fixed", "live", "newest"])
    error_message = "An alias needs a published version."
  }

  assert {
    condition     = aws_sfn_alias.this["live"].name == "live" && aws_sfn_alias.this["live"].description == "Shop" && [for route in aws_sfn_alias.this["live"].routing_configuration : "${route.state_machine_version_arn} ${route.weight}"] == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:4 10", "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:3 90"]
    error_message = "The newest version gets 10 percent, version 3 the rest."
  }

  assert {
    condition     = [for route in aws_sfn_alias.this["newest"].routing_configuration : "${route.state_machine_version_arn} ${route.weight}"] == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:4 100"] && [for route in aws_sfn_alias.this["fixed"].routing_configuration : "${route.state_machine_version_arn} ${route.weight}"] == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:2 100"] && [for route in aws_sfn_alias.this["both"].routing_configuration : "${route.state_machine_version_arn} ${route.weight}"] == ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:2 99", "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:1 1"]
    error_message = "An alias points to the newest version, or to the given ones."
  }
}

run "aliases_off" {
  command   = apply
  state_key = "aliases"

  assert {
    condition     = length(aws_sfn_alias.this) == 0 && !aws_sfn_state_machine.this.publish && output.version_arn == null
    error_message = "Without aliases no version is published."
  }
}

run "versions_only" {
  command = apply

  variables {
    publish_versions = true
  }

  assert {
    condition     = aws_sfn_state_machine.this.publish && length(aws_sfn_alias.this) == 0 && output.version_arn == "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow:4"
    error_message = "Versions work without an alias."
  }
}

run "activities" {
  command   = apply
  state_key = "activities"

  variables {
    activities                        = ["check"]
    kms_data_key_reuse_period_seconds = 60
    tags                              = { Team = "orders", Name = "wrong" }
  }

  assert {
    condition     = aws_sfn_activity.this["check"].name == "shop-dev-flow-check" && aws_sfn_activity.this["check"].encryption_configuration[0].type == "CUSTOMER_MANAGED_KMS_KEY" && aws_sfn_activity.this["check"].encryption_configuration[0].kms_key_id == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && aws_sfn_activity.this["check"].encryption_configuration[0].kms_data_key_reuse_period_seconds == 60 && aws_sfn_state_machine.this.encryption_configuration[0].kms_data_key_reuse_period_seconds == 60
    error_message = "The activity uses the same key."
  }

  assert {
    condition     = aws_sfn_activity.this["check"].tags["Name"] == "shop-dev-flow-check" && aws_sfn_activity.this["check"].tags["Team"] == "orders" && aws_sfn_state_machine.this.tags["Name"] == "shop-dev-flow"
    error_message = "The governance tags must win, and the activity has its own name."
  }

  assert {
    condition     = local.role_policies["run-workflow"]["UseKeyForActivities"].conditions[0].variable == "kms:EncryptionContext:aws:states:activityArn" && local.role_policies["run-workflow"]["UseKeyForActivities"].conditions[0].values == ["arn:aws:states:us-east-1:111122223333:activity:shop-dev-flow-check"]
    error_message = "The role uses the key for the activity."
  }

  assert {
    condition     = output.activity_arns == tomap({ check = "arn:aws:states:us-east-1:111122223333:activity:shop-dev-flow-check" }) && jsondecode(output.worker_policy_json) == { Version = "2012-10-17", Statement = [{ Sid = "TakeTasks", Effect = "Allow", Action = ["states:DescribeActivity", "states:GetActivityTask"], Resource = ["arn:aws:states:us-east-1:111122223333:activity:shop-dev-flow-check"] }, { Sid = "AnswerTasks", Effect = "Allow", Action = ["states:SendTaskFailure", "states:SendTaskHeartbeat", "states:SendTaskSuccess"], Resource = ["*"] }, { Sid = "ReadTasks", Effect = "Allow", Action = ["kms:Decrypt"], Resource = ["arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111"], Condition = { StringEquals = { "kms:EncryptionContext:aws:states:activityArn" = ["arn:aws:states:us-east-1:111122223333:activity:shop-dev-flow-check"] } } }] }
    error_message = "The worker takes tasks only from this activity."
  }

  assert {
    condition     = terraform_data.activity_encryption[0].input.kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && terraform_data.activity_encryption[0].input.kms_data_key_reuse_period_seconds == 60 && terraform_data.activity_encryption[0].input.type == "CUSTOMER_MANAGED_KMS_KEY"
    error_message = "A new key must replace the activity, because AWS cannot change it."
  }
}

run "activities_off" {
  command   = apply
  state_key = "activities"

  assert {
    condition     = length(aws_sfn_activity.this) == 0 && length(terraform_data.activity_encryption) == 0 && aws_sfn_state_machine.this.name == "shop-dev-flow"
    error_message = "Without activities they go, and the workflow stays."
  }
}

run "logs" {
  command   = apply
  state_key = "logs"

  variables {
    execution_logs  = { create = true, level = "ERROR", include_data = true, retention_in_days = 30 }
    tracing_enabled = true
  }

  assert {
    condition     = aws_sfn_state_machine.this.logging_configuration[0].level == "ERROR" && aws_sfn_state_machine.this.logging_configuration[0].include_execution_data && aws_sfn_state_machine.this.logging_configuration[0].log_destination == "arn:aws:logs:us-east-1:111122223333:log-group:mocked:*" && aws_sfn_state_machine.this.tracing_configuration[0].enabled
    error_message = "Logs and traces must reach the state machine."
  }

  assert {
    condition     = module.log_group[0].kms_key_arn == "arn:aws:kms:us-east-1:111122223333:key/11111111-1111-4111-8111-111111111111" && output.log_group_arn == "arn:aws:logs:us-east-1:111122223333:log-group:mocked" && module.log_group[0].name == "/aws/vendedlogs/step-functions/shop-dev-flow/executions"
    error_message = "The log group has the key of the module and the name for logs that AWS delivers."
  }

  assert {
    condition     = toset(keys(local.role_policies["run-workflow"])) == toset(["DeliverLogs", "SendTraces", "UseKeyForExecutions", "UseKeyForLogs"]) && local.role_policies["run-workflow"]["DeliverLogs"].resources == ["*"] && contains(local.role_policies["run-workflow"]["DeliverLogs"].actions, "logs:CreateLogDelivery") && length(local.role_policies["run-workflow"]["DeliverLogs"].actions) == 10 && length(local.role_policies["run-workflow"]["SendTraces"].actions) == 4
    error_message = "Logs and traces need their rights."
  }

  assert {
    condition     = local.role_policies["run-workflow"]["UseKeyForLogs"].actions == ["kms:GenerateDataKey"] && local.role_policies["run-workflow"]["UseKeyForLogs"].conditions[0].variable == "kms:EncryptionContext:SourceArn" && local.role_policies["run-workflow"]["UseKeyForLogs"].conditions[0].values == ["arn:aws:logs:us-east-1:111122223333:*"]
    error_message = "The log delivery needs the key."
  }
}

run "logs_off" {
  command   = apply
  state_key = "logs"

  assert {
    condition     = length(module.log_group) == 0 && aws_sfn_state_machine.this.logging_configuration[0].level == "OFF" && toset(keys(local.role_policies["run-workflow"])) == toset(["UseKeyForExecutions"])
    error_message = "Without logs the group and the rights go."
  }
}

run "alarms" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", thresholds = { failed = 5, slow = 1.5 } }
  }

  assert {
    condition     = { for key, alarm in local.alarms : key => jsonencode([alarm.metric_name, alarm.threshold, alarm.statistic, alarm.extended_statistic]) } == { failed = jsonencode(["ExecutionsFailed", 5, "Sum", null]), timed_out = jsonencode(["ExecutionsTimedOut", 1, "Sum", null]), throttled = jsonencode(["ExecutionThrottled", 1, "Sum", null]), slow = jsonencode(["ExecutionTime", 1500, null, "p95"]) }
    error_message = "Each alarm has its metric, and slow is given in seconds."
  }

  assert {
    condition     = alltrue([for alarm in values(local.alarms) : alarm.dimensions == { StateMachineArn = "arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow" } && alarm.namespace == "AWS/States"]) && toset(keys(output.alarm_arns)) == toset(["failed", "slow", "throttled", "timed_out"])
    error_message = "The alarms look only at this state machine."
  }
}

run "alarms_without_slow_and_disabled" {
  command   = apply
  state_key = "alarms"

  variables {
    alarms = { create = true, disabled = ["failed", "throttled"], thresholds = { failed = 5 } }
  }

  assert {
    condition     = toset(keys(output.alarm_arns)) == toset(["timed_out"])
    error_message = "disabled wins, and slow needs a threshold."
  }
}

run "alarms_off" {
  command   = apply
  state_key = "alarms"

  assert {
    condition     = length(output.alarm_arns) == 0 && aws_sfn_state_machine.this.name == "shop-dev-flow"
    error_message = "Without alarms they go, and the workflow stays."
  }
}

run "alerts" {
  command   = apply
  state_key = "alerts"

  variables {
    alerts = {
      problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" }
      all      = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:other", events = ["started", "succeeded", "failed", "timed_out", "aborted", "pending_redrive"], enabled = false }
    }
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.alert["problems"].event_pattern) == { source = ["aws.states"], "detail-type" = ["Step Functions Execution Status Change"], detail = { status = ["ABORTED", "FAILED", "TIMED_OUT"], stateMachineArn = ["arn:aws:states:us-east-1:111122223333:stateMachine:shop-dev-flow"] } }
    error_message = "The rule must see only problems of this state machine."
  }

  assert {
    condition     = toset(jsondecode(aws_cloudwatch_event_rule.alert["all"].event_pattern).detail.status) == toset(["ABORTED", "FAILED", "PENDING_REDRIVE", "RUNNING", "SUCCEEDED", "TIMED_OUT"]) && aws_cloudwatch_event_rule.alert["all"].state == "DISABLED" && aws_cloudwatch_event_rule.alert["problems"].state == "ENABLED"
    error_message = "All events can be chosen, and an alert can be paused."
  }

  assert {
    condition     = aws_cloudwatch_event_rule.alert["problems"].name == "shop-dev-flow-step-functions-problems" && aws_cloudwatch_event_rule.alert["problems"].event_bus_name == "default" && aws_cloudwatch_event_rule.alert["problems"].tags["Name"] == "shop-dev-flow-step-functions-problems" && aws_cloudwatch_event_target.alert["problems"].arn == "arn:aws:sns:us-east-1:111122223333:alerts" && aws_cloudwatch_event_target.alert["problems"].rule == "shop-dev-flow-step-functions-problems"
    error_message = "Name, bus, tags and target of the rule."
  }
}

run "alerts_off" {
  command   = apply
  state_key = "alerts"

  assert {
    condition     = length(aws_cloudwatch_event_rule.alert) == 0 && length(aws_cloudwatch_event_target.alert) == 0 && aws_sfn_state_machine.this.name == "shop-dev-flow"
    error_message = "Without alerts the rules go, and the workflow stays."
  }
}

run "china" {
  command   = apply
  providers = { aws = aws.china }

  variables {
    kms_key_arn = "arn:aws-cn:kms:cn-north-1:111122223333:key/11111111-1111-4111-8111-111111111111"
    access      = { state_machines = ["arn:aws-cn:states:cn-north-1:111122223333:stateMachine:child"] }
  }

  assert {
    condition     = local.state_machine_arn == "arn:aws-cn:states:cn-north-1:111122223333:stateMachine:shop-dev-flow" && local.role_policies["use-resources"]["WaitForJobs"].resources == ["arn:aws-cn:events:cn-north-1:111122223333:rule/StepFunctionsGetEventsForStepFunctionsExecutionRule"]
    error_message = "ARNs must use the partition and Region of the provider."
  }
}

run "limits" {
  command = plan

  variables {
    name                              = "a23456789012345678901234567890123456789012345678901234567890123456789"
    kms_data_key_reuse_period_seconds = 900
    aliases                           = { "A.b_c-1" = { version = 5, percent = 1, other_version = 4 } }
    execution_logs                    = { retention_in_days = 0, level = "FATAL" }
  }

  assert {
    condition     = length(aws_sfn_state_machine.this.name) <= 80 && aws_sfn_state_machine.this.encryption_configuration[0].kms_data_key_reuse_period_seconds == 900
    error_message = "The longest values must work."
  }
}

run "bad_application" {
  command         = plan
  expect_failures = [var.application]

  variables {
    application = "Shop"
  }
}

run "bad_environment" {
  command         = plan
  expect_failures = [var.environment]

  variables {
    environment = "production"
  }
}

run "bad_name" {
  command         = plan
  expect_failures = [var.name]

  variables {
    name = "flow_1"
  }
}

run "long_name" {
  command         = plan
  expect_failures = [var.name]

  variables {
    name = "a23456789012345678901234567890123456789012345678901234567890123456789012345"
  }
}

run "too_many_tags" {
  command         = plan
  expect_failures = [var.tags]

  variables {
    tags = { for number in range(47) : "tag${number}" => "x" }
  }
}

run "bad_tag" {
  command         = plan
  expect_failures = [var.tags]

  variables {
    tags = { "a#b" = "x" }
  }
}

run "aws_tag" {
  command         = plan
  expect_failures = [var.tags]

  variables {
    tags = { "AWS:x" = "x" }
  }
}

run "bad_type" {
  command         = plan
  expect_failures = [var.type]

  variables {
    type = "FAST"
  }
}

run "definition_without_states" {
  command         = plan
  expect_failures = [var.definition]

  variables {
    definition = "{\"StartAt\":\"Done\"}"
  }
}

run "long_definition" {
  command         = plan
  expect_failures = [var.definition]

  variables {
    definition = jsonencode({ StartAt = "Done", States = { Done = { Type = "Succeed" } }, Comment = join("", [for number in range(1024) : format("%01024d", number)]) })
  }
}

run "express_with_sync" {
  command         = plan
  expect_failures = [var.definition]

  variables {
    type       = "EXPRESS"
    definition = "{\"StartAt\":\"Job\",\"States\":{\"Job\":{\"Type\":\"Task\",\"Resource\": \"arn:aws:states:::states:startExecution.sync:2\",\"End\":true}}}"
  }
}

run "express_with_token" {
  command         = plan
  expect_failures = [var.definition]

  variables {
    type       = "EXPRESS"
    definition = "{\"StartAt\":\"Job\",\"States\":{\"Job\":{\"Type\":\"Task\",\"Resource\":\"arn:aws:states:::sqs:sendMessage.waitForTaskToken\",\"End\":true}}}"
  }
}

run "express_with_activity_task" {
  command         = plan
  expect_failures = [var.definition]

  variables {
    type       = "EXPRESS"
    definition = "{\"StartAt\":\"Job\",\"States\":{\"Job\":{\"Type\":\"Task\",\"Resource\":\"arn:aws:states:us-east-1:111122223333:activity:x\",\"End\":true}}}"
  }
}

run "bad_encryption" {
  command         = plan
  expect_failures = [var.encryption]

  variables {
    encryption = "off"
  }
}

run "key_alias" {
  command         = plan
  expect_failures = [var.kms_key_arn]

  variables {
    kms_key_arn = "alias/flow"
  }
}

run "missing_key" {
  command         = plan
  expect_failures = [var.kms_key_arn]

  variables {
    kms_key_arn = null
  }
}

run "bad_reuse_period" {
  command         = plan
  expect_failures = [var.kms_data_key_reuse_period_seconds]

  variables {
    kms_data_key_reuse_period_seconds = 59
  }
}

run "reuse_period_with_aws_key" {
  command         = plan
  expect_failures = [var.kms_data_key_reuse_period_seconds]

  variables {
    encryption                        = "aws_key"
    kms_key_arn                       = null
    kms_data_key_reuse_period_seconds = 300
  }
}

run "bad_functions" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { functions = ["charge-card"] }
  }
}

run "bad_state_machines" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { state_machines = ["arn:aws:states:us-east-1:111122223333:execution:child:1"] }
  }
}

run "bad_queues" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { queues = ["https://sqs.us-east-1.amazonaws.com/111122223333/q"] }
  }
}

run "bad_topics" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { topics = ["*"] }
  }
}

run "bad_tables" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { tables = ["orders"] }
  }
}

run "bad_event_buses" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { event_buses = ["default"] }
  }
}

run "bad_ecs_tasks" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { ecs_tasks = [{ cluster_arn = "main", task_definition_arn = "arn:aws:ecs:us-east-1:111122223333:task-definition/job" }] }
  }
}

run "bad_http_endpoints" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { http_endpoints = { Any = { url = "https://*", connection_arn = "arn:aws:events:us-east-1:111122223333:connection/pay/11111111-1111-4111-8111-111111111111" } } }
  }
}

run "bad_http_method" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { http_endpoints = { Any = { url = "https://api.example.com/x", methods = ["get"], connection_arn = "arn:aws:events:us-east-1:111122223333:connection/pay/11111111-1111-4111-8111-111111111111" } } }
  }
}

run "bad_assume_roles" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { assume_roles = ["arn:aws:iam::444455556666:role/*"] }
  }
}

run "bad_kms_keys" {
  command         = plan
  expect_failures = [var.access]

  variables {
    access = { kms_keys = ["alias/queue"] }
  }
}

run "express_with_distributed_map" {
  command         = plan
  expect_failures = [var.access]

  variables {
    type   = "EXPRESS"
    access = { distributed_map = true }
  }
}

run "bad_statement_sid" {
  command         = plan
  expect_failures = [var.policy_statements]

  variables {
    policy_statements = { "a-b" = { actions = ["glue:StartJobRun"], resources = ["*"] } }
  }
}

run "bad_statement_action" {
  command         = plan
  expect_failures = [var.policy_statements]

  variables {
    policy_statements = { Glue = { actions = ["glue:*"], resources = ["*"] } }
  }
}

run "bad_statement_resource" {
  command         = plan
  expect_failures = [var.policy_statements]

  variables {
    policy_statements = { Glue = { actions = ["glue:StartJobRun"], resources = ["job"] } }
  }
}

run "bad_statement_condition" {
  command         = plan
  expect_failures = [var.policy_statements]

  variables {
    policy_statements = { Glue = { actions = ["glue:StartJobRun"], resources = ["*"], conditions = [{ test = "StringEquals", variable = "aws:ResourceAccount", values = [] }] } }
  }
}

run "bad_managed_policy" {
  command         = plan
  expect_failures = [var.managed_policy_arns]

  variables {
    managed_policy_arns = ["ReadOnly"]
  }
}

run "bad_boundary" {
  command         = plan
  expect_failures = [var.permissions_boundary_arn]

  variables {
    permissions_boundary_arn = "boundary"
  }
}

run "bad_role" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role = { arn = "mine" }
  }
}

run "role_with_access" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role   = { arn = "arn:aws:iam::111122223333:role/mine" }
    access = { topics = ["arn:aws:sns:us-east-1:111122223333:t"] }
  }
}

run "role_with_boundary" {
  command         = plan
  expect_failures = [var.role]

  variables {
    role                     = { arn = "arn:aws:iam::111122223333:role/mine" }
    permissions_boundary_arn = "arn:aws:iam::111122223333:policy/boundary"
  }
}

run "bad_alias_name" {
  command         = plan
  expect_failures = [var.aliases]

  variables {
    aliases = { "12" = {} }
  }
}

run "bad_alias_version" {
  command         = plan
  expect_failures = [var.aliases]

  variables {
    aliases = { live = { version = 0 } }
  }
}

run "percent_without_other_version" {
  command         = plan
  expect_failures = [var.aliases]

  variables {
    aliases = { live = { percent = 10 } }
  }
}

run "same_version_twice" {
  command         = plan
  expect_failures = [var.aliases]

  variables {
    aliases = { live = { version = 3, percent = 10, other_version = 3 } }
  }
}

run "bad_activity" {
  command         = plan
  expect_failures = [var.activities]

  variables {
    activities = ["Check"]
  }
}

run "express_with_activities" {
  command         = plan
  expect_failures = [var.activities]

  variables {
    type       = "EXPRESS"
    activities = ["check"]
  }
}

run "bad_log_level" {
  command         = plan
  expect_failures = [var.execution_logs]

  variables {
    execution_logs = { level = "OFF" }
  }
}

run "bad_log_retention" {
  command         = plan
  expect_failures = [var.execution_logs]

  variables {
    execution_logs = { retention_in_days = 4 }
  }
}

run "bad_alarm_topic" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { sns_topic_arn = "alerts" }
  }
}

run "bad_alarm_key" {
  command         = plan
  expect_failures = [var.alarms]

  variables {
    alarms = { thresholds = { broken = 1 } }
  }
}

run "bad_alert_label" {
  command         = plan
  expect_failures = [var.alerts]

  variables {
    alerts = { "On Call" = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }
}

run "bad_alert_topic" {
  command         = plan
  expect_failures = [var.alerts]

  variables {
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts.fifo" } }
  }
}

run "bad_alert_event" {
  command         = plan
  expect_failures = [var.alerts]

  variables {
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts", events = ["broken"] } }
  }
}

run "express_with_alerts" {
  command         = plan
  expect_failures = [var.alerts]

  variables {
    type   = "EXPRESS"
    alerts = { problems = { sns_topic_arn = "arn:aws:sns:us-east-1:111122223333:alerts" } }
  }
}

run "disabled_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Disabled"
      enabled        = false
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "key_of_aws" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "AWS"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "asymmetric_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "RSA_2048"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "111122223333"
    }
  }
}

run "signing_key" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "SIGN_VERIFY"
      aws_account_id = "111122223333"
    }
  }
}

run "key_of_another_account" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  override_data {
    target = data.aws_kms_key.this
    values = {
      key_state      = "Enabled"
      enabled        = true
      key_manager    = "CUSTOMER"
      key_spec       = "SYMMETRIC_DEFAULT"
      key_usage      = "ENCRYPT_DECRYPT"
      aws_account_id = "444455556666"
    }
  }
}

run "key_of_another_region" {
  command         = plan
  expect_failures = [data.aws_kms_key.this]

  variables {
    kms_key_arn = "arn:aws:kms:eu-west-1:111122223333:key/11111111-1111-4111-8111-111111111111"
  }
}
