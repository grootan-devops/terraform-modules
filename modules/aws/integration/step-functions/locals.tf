locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  account_id    = data.aws_caller_identity.current.account_id
  region        = data.aws_region.current.region

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  arn_prefix = {
    for service in ["events", "logs", "secretsmanager", "states"] :
    service => "arn:${data.aws_partition.current.partition}:${service}:${local.region}:${local.account_id}"
  }

  state_machine_arn = "${local.arn_prefix.states}:stateMachine:${local.rendered_name}"
  execution_arn     = "${local.arn_prefix.states}:execution:${local.rendered_name}"
  activity_arns     = [for activity in sort(var.activities) : "${local.arn_prefix.states}:activity:${local.rendered_name}-${activity}"]

  standard                          = var.type == "STANDARD"
  publish                           = var.publish_versions || length(var.aliases) > 0
  customer_key                      = var.encryption == "customer_key"
  encryption_type                   = local.customer_key ? "CUSTOMER_MANAGED_KMS_KEY" : "AWS_OWNED_KEY"
  kms_data_key_reuse_period_seconds = local.customer_key ? coalesce(var.kms_data_key_reuse_period_seconds, 300) : null
  role_arn                          = var.role == null ? module.role[0].arn : var.role.arn

  child_state_machine_arns = [for arn in var.access.state_machines : join(":", slice(split(":", arn), 0, 7))]

  sync_rules = local.standard ? concat(
    length(var.access.state_machines) > 0 ? ["StepFunctionsGetEventsForStepFunctionsExecutionRule"] : [],
    length(var.access.ecs_tasks) > 0 ? ["StepFunctionsGetEventsForECSTaskRule"] : [],
  ) : []

  workflow_statements = {
    UseKeyForExecutions = {
      enabled    = local.customer_key
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = [var.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:states:stateMachineArn", values = [local.state_machine_arn] }]
    }

    UseKeyForActivities = {
      enabled    = local.customer_key && length(var.activities) > 0
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = [var.kms_key_arn]
      conditions = [{ test = "StringEquals", variable = "kms:EncryptionContext:aws:states:activityArn", values = local.activity_arns }]
    }

    UseKeyForLogs = {
      enabled    = local.customer_key && var.execution_logs.create
      actions    = ["kms:GenerateDataKey"]
      resources  = [var.kms_key_arn]
      conditions = [{ test = "StringLike", variable = "kms:EncryptionContext:SourceArn", values = ["${local.arn_prefix.logs}:*"] }]
    }

    DeliverLogs = {
      enabled = var.execution_logs.create
      actions = [
        "logs:CreateLogDelivery", "logs:CreateLogStream", "logs:DeleteLogDelivery", "logs:DescribeLogGroups", "logs:DescribeResourcePolicies",
        "logs:GetLogDelivery", "logs:ListLogDeliveries", "logs:PutLogEvents", "logs:PutResourcePolicy", "logs:UpdateLogDelivery",
      ]
      resources  = ["*"]
      conditions = []
    }

    SendTraces = {
      enabled    = var.tracing_enabled
      actions    = ["xray:GetSamplingRules", "xray:GetSamplingTargets", "xray:PutTelemetryRecords", "xray:PutTraceSegments"]
      resources  = ["*"]
      conditions = []
    }

    StartMapRuns = {
      enabled    = var.access.distributed_map
      actions    = ["states:StartExecution"]
      resources  = [local.state_machine_arn]
      conditions = []
    }

    FollowMapRuns = {
      enabled    = var.access.distributed_map
      actions    = ["states:DescribeExecution"]
      resources  = ["${local.execution_arn}:*", "${local.execution_arn}/*:*"]
      conditions = []
    }

    RedriveMapRuns = {
      enabled    = var.access.distributed_map
      actions    = ["states:RedriveExecution"]
      resources  = ["${local.execution_arn}/*:*"]
      conditions = []
    }
  }

  access_statements = {
    InvokeFunctions = {
      enabled    = length(var.access.functions) > 0
      actions    = ["lambda:InvokeFunction"]
      resources  = flatten([for arn in var.access.functions : length(split(":", arn)) == 7 ? [arn, "${arn}:*"] : [arn]])
      conditions = []
    }

    StartStateMachines = {
      enabled    = length(var.access.state_machines) > 0
      actions    = ["states:StartExecution", "states:StartSyncExecution"]
      resources  = local.child_state_machine_arns
      conditions = []
    }

    FollowStateMachines = {
      enabled    = local.standard && length(var.access.state_machines) > 0
      actions    = ["states:DescribeExecution", "states:StopExecution"]
      resources  = [for arn in local.child_state_machine_arns : "${replace(arn, ":stateMachine:", ":execution:")}:*"]
      conditions = []
    }

    WaitForJobs = {
      enabled    = length(local.sync_rules) > 0
      actions    = ["events:DescribeRule", "events:PutRule", "events:PutTargets"]
      resources  = [for rule in local.sync_rules : "${local.arn_prefix.events}:rule/${rule}"]
      conditions = []
    }

    SendToQueues = {
      enabled    = length(var.access.queues) > 0
      actions    = ["sqs:SendMessage"]
      resources  = var.access.queues
      conditions = []
    }

    PublishToTopics = {
      enabled    = length(var.access.topics) > 0
      actions    = ["sns:Publish"]
      resources  = var.access.topics
      conditions = []
    }

    UseTables = {
      enabled    = length(var.access.tables) > 0
      actions    = ["dynamodb:DeleteItem", "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem"]
      resources  = var.access.tables
      conditions = []
    }

    PutEvents = {
      enabled    = length(var.access.event_buses) > 0
      actions    = ["events:PutEvents"]
      resources  = var.access.event_buses
      conditions = []
    }

    AssumeRoles = {
      enabled    = length(var.access.assume_roles) > 0
      actions    = ["sts:AssumeRole"]
      resources  = var.access.assume_roles
      conditions = []
    }

    UseKeysOfTargets = {
      enabled    = length(var.access.kms_keys) > 0
      actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources  = var.access.kms_keys
      conditions = []
    }

    ReadConnections = {
      enabled    = length(var.access.http_endpoints) > 0
      actions    = ["events:RetrieveConnectionCredentials"]
      resources  = [for endpoint in values(var.access.http_endpoints) : endpoint.connection_arn]
      conditions = []
    }

    ReadConnectionSecrets = {
      enabled    = length(var.access.http_endpoints) > 0
      actions    = ["secretsmanager:DescribeSecret", "secretsmanager:GetSecretValue"]
      resources  = ["${local.arn_prefix.secretsmanager}:secret:events!connection/*"]
      conditions = []
    }
  }

  http_statements = {
    for label, endpoint in var.access.http_endpoints : "CallHttp${label}" => {
      actions   = ["states:InvokeHTTPEndpoint"]
      resources = [local.state_machine_arn]
      conditions = [
        { test = "StringLike", variable = "states:HTTPEndpoint", values = [endpoint.url] },
        { test = "StringEquals", variable = "states:HTTPMethod", values = endpoint.methods },
      ]
    }
  }

  ecs_statements = merge(
    {
      for index, task in var.access.ecs_tasks : "RunEcsTask${index}" => {
        actions    = ["ecs:RunTask"]
        resources  = [can(regex(":task-definition/[^:]+$", task.task_definition_arn)) ? "${task.task_definition_arn}:*" : task.task_definition_arn]
        conditions = [{ test = "ArnEquals", variable = "ecs:cluster", values = [task.cluster_arn] }]
      }
    },
    {
      for index, task in var.access.ecs_tasks : "FollowEcsTask${index}" => {
        actions    = ["ecs:DescribeTasks", "ecs:StopTask"]
        resources  = ["${replace(task.cluster_arn, ":cluster/", ":task/")}/*"]
        conditions = []
      } if local.standard
    },
    {
      for index, task in var.access.ecs_tasks : "PassEcsRoles${index}" => {
        actions    = ["iam:PassRole"]
        resources  = task.role_arns
        conditions = [{ test = "StringEquals", variable = "iam:PassedToService", values = ["ecs-tasks.amazonaws.com"] }]
      } if length(task.role_arns) > 0
    },
  )

  role_policies = {
    run-workflow = {
      for sid, statement in local.workflow_statements :
      sid => { effect = "Allow", actions = statement.actions, resources = statement.resources, conditions = statement.conditions } if statement.enabled
    }

    use-resources = merge(
      {
        for sid, statement in local.access_statements :
        sid => { effect = "Allow", actions = statement.actions, resources = statement.resources, conditions = statement.conditions } if statement.enabled
      },
      local.http_statements,
      local.ecs_statements,
    )

    own-statements = var.policy_statements
  }

  start_actions = local.standard ? ["states:StartExecution"] : ["states:StartExecution", "states:StartSyncExecution"]

  start_policy = {
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "StartWorkflow", Effect = "Allow", Action = local.start_actions, Resource = [aws_sfn_state_machine.this.arn] }],
      [
        for key_arn in [var.kms_key_arn] : {
          Sid       = "ReadResultOfSyncStart"
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = [key_arn]
          Condition = { StringEquals = { "kms:EncryptionContext:aws:states:stateMachineArn" = [aws_sfn_state_machine.this.arn] } }
        } if local.customer_key && !local.standard
      ],
    )
  }

  worker_policy = {
    Version = "2012-10-17"
    Statement = concat(
      [
        {
          Sid      = "TakeTasks"
          Effect   = "Allow"
          Action   = ["states:DescribeActivity", "states:GetActivityTask"]
          Resource = [for activity in aws_sfn_activity.this : activity.arn]
        },
        {
          Sid      = "AnswerTasks"
          Effect   = "Allow"
          Action   = ["states:SendTaskFailure", "states:SendTaskHeartbeat", "states:SendTaskSuccess"]
          Resource = ["*"]
        },
      ],
      [
        for key_arn in [var.kms_key_arn] : {
          Sid       = "ReadTasks"
          Effect    = "Allow"
          Action    = ["kms:Decrypt"]
          Resource  = [key_arn]
          Condition = { StringEquals = { "kms:EncryptionContext:aws:states:activityArn" = [for activity in aws_sfn_activity.this : activity.arn] } }
        } if local.customer_key
      ],
    )
  }

  event_statuses = {
    started         = "RUNNING"
    succeeded       = "SUCCEEDED"
    failed          = "FAILED"
    timed_out       = "TIMED_OUT"
    aborted         = "ABORTED"
    pending_redrive = "PENDING_REDRIVE"
  }

  alarm_settings = {
    failed = {
      metric    = "ExecutionsFailed"
      statistic = "Sum"
      threshold = lookup(var.alarms.thresholds, "failed", 1)
      text      = "or more executions failed in 5 minutes. Open the failed execution in the console, or the logs of an Express workflow, and look at the first failed state."
    }

    timed_out = {
      metric    = "ExecutionsTimedOut"
      statistic = "Sum"
      threshold = lookup(var.alarms.thresholds, "timed_out", 1)
      text      = "or more executions ran into their time limit in 5 minutes. Look which state waits, and check the service that it calls and TimeoutSeconds."
    }

    throttled = {
      metric    = "ExecutionThrottled"
      statistic = "Sum"
      threshold = lookup(var.alarms.thresholds, "throttled", 1)
      text      = "or more state changes were slowed down in 5 minutes. Ask AWS for a higher StateTransition quota, or start fewer executions at the same time."
    }

    slow = {
      metric    = "ExecutionTime"
      statistic = "p95"
      threshold = lookup(var.alarms.thresholds, "slow", 0) * 1000
      text      = "milliseconds or more for the slowest 5 percent of the executions. Look which state takes longer than usual."
    }
  }

  alarms = {
    for key, alarm in local.alarm_settings : key => {
      description         = "${local.rendered_name}: ${alarm.threshold} ${alarm.text}"
      namespace           = "AWS/States"
      metric_name         = alarm.metric
      dimensions          = { StateMachineArn = aws_sfn_state_machine.this.arn }
      statistic           = alarm.statistic == "Sum" ? "Sum" : null
      extended_statistic  = alarm.statistic == "Sum" ? null : alarm.statistic
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = alarm.threshold
      period              = 300
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (key != "slow" || contains(keys(var.alarms.thresholds), "slow")) && (key != "throttled" || local.standard)
  }
}
