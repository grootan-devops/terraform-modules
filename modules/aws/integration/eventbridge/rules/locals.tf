locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  short_name    = length(local.rendered_name) > 46 ? "${substr(local.rendered_name, 0, 40)}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  stores_data = var.classic_bus != null || length(var.archives) > 0

  bus_name         = var.classic_bus == null ? var.bus_name : coalesce(var.classic_bus.partner_event_source, local.rendered_name)
  created_bus_name = var.classic_bus == null ? var.bus_name : aws_cloudwatch_event_bus.this[0].name
  planned_bus_arn  = "arn:${local.partition}:events:${local.region}:${local.account_id}:event-bus/${local.bus_name}"
  bus_arn          = var.classic_bus == null ? local.planned_bus_arn : aws_cloudwatch_event_bus.this[0].arn
  rule_arn_prefix  = "arn:${local.partition}:events:${local.region}:${local.account_id}:rule${local.bus_name == "default" ? "" : "/${local.bus_name}"}"

  bus_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      for label, publisher in var.publishers : merge(
        {
          Sid       = label
          Effect    = "Allow"
          Principal = { AWS = publisher.organization_id == null ? publisher.arn : "*" }
          Action    = "events:PutEvents"
          Resource  = local.planned_bus_arn
        },
        publisher.organization_id == null && length(publisher.sources) == 0 ? {} : {
          Condition = merge(
            publisher.organization_id == null ? {} : { StringEquals = { "aws:PrincipalOrgID" = publisher.organization_id } },
            length(publisher.sources) == 0 ? {} : { "ForAllValues:StringEquals" = { "events:source" = publisher.sources } },
          )
        },
      )
    ]
  })

  publisher_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "SendEvents"
      Effect   = "Allow"
      Action   = "events:PutEvents"
      Resource = concat([local.bus_arn], var.global_endpoint == null ? [] : [var.global_endpoint.secondary_bus_arn])
    }]
  })

  log_types = !var.bus_logs.create ? toset([]) : toset({
    ERROR = ["ERROR"]
    INFO  = ["ERROR", "INFO"]
    TRACE = ["ERROR", "INFO", "TRACE"]
  }[var.bus_logs.level])

  target_types = {
    api-destination    = { arn = "events:[a-z0-9-]+:[0-9]{12}:api-destination/[A-Za-z0-9_.-]+/[0-9a-f-]+", role = true, other_account = false, actions = ["events:InvokeApiDestination"] }
    api-gateway        = { arn = "execute-api:[a-z0-9-]+:[0-9]{12}:[a-z0-9]+/[^ ]+", role = false, other_account = true, actions = ["execute-api:Invoke"] }
    appsync            = { arn = "appsync:[a-z0-9-]+:[0-9]{12}:endpoints/graphql-api/[A-Za-z0-9-]+", role = true, other_account = false, actions = [] }
    batch              = { arn = "batch:[a-z0-9-]+:[0-9]{12}:job-queue/[A-Za-z0-9_-]+", role = true, other_account = false, actions = [] }
    codebuild          = { arn = "codebuild:[a-z0-9-]+:[0-9]{12}:project/[A-Za-z0-9_-]+", role = true, other_account = false, actions = ["codebuild:StartBuild", "codebuild:StartBuildBatch"] }
    codepipeline       = { arn = "codepipeline:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9.@_-]+", role = true, other_account = false, actions = ["codepipeline:StartPipelineExecution"] }
    ecs                = { arn = "ecs:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+", role = true, other_account = false, actions = [] }
    event-bus          = { arn = "events:[a-z0-9-]+:[0-9]{12}:event-bus(v2)?/[A-Za-z0-9/_.-]+", role = true, other_account = true, actions = ["events:PutEvents", "events:PutRawEvents"] }
    firehose           = { arn = "firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]+", role = true, other_account = false, actions = ["firehose:PutRecord", "firehose:PutRecordBatch"] }
    glue-workflow      = { arn = "glue:[a-z0-9-]+:[0-9]{12}:workflow/.+", role = true, other_account = false, actions = ["glue:notifyEvent"] }
    image-builder      = { arn = "imagebuilder:[a-z0-9-]+:[0-9]{12}:image-pipeline/[A-Za-z0-9_-]+", role = true, other_account = false, actions = ["imagebuilder:StartImagePipelineExecution"] }
    kinesis            = { arn = "kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]+", role = true, other_account = true, actions = ["kinesis:PutRecord"] }
    lambda             = { arn = "lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?", role = false, other_account = true, actions = ["lambda:InvokeFunction"] }
    log-group          = { arn = "logs:[a-z0-9-]+:[0-9]{12}:log-group:[A-Za-z0-9_./#-]+", role = false, other_account = false, actions = [] }
    redshift           = { arn = "(redshift:[a-z0-9-]+:[0-9]{12}:cluster:|redshift-serverless:[a-z0-9-]+:[0-9]{12}:workgroup/)[a-z0-9-]+", role = true, other_account = false, actions = [] }
    run-command        = { arn = "ssm:[a-z0-9-]+:([0-9]{12}|amazon)?:document/[A-Za-z0-9_.-]+", role = true, other_account = false, actions = [] }
    sagemaker-pipeline = { arn = "sagemaker:[a-z0-9-]+:[0-9]{12}:pipeline/[A-Za-z0-9-]+", role = true, other_account = false, actions = ["sagemaker:StartPipelineExecution"] }
    sns                = { arn = "sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+", role = false, other_account = true, actions = ["sns:Publish"] }
    sqs                = { arn = "sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+([.]fifo)?", role = false, other_account = true, actions = ["sqs:SendMessage"] }
    ssm-automation     = { arn = "ssm:[a-z0-9-]+:([0-9]{12})?:automation-definition/[A-Za-z0-9_.-]+(:[^ ]+)?", role = true, other_account = false, actions = ["ssm:StartAutomationExecution"] }
    step-functions     = { arn = "states:[a-z0-9-]+:[0-9]{12}:stateMachine:[^ ]+", role = true, other_account = false, actions = ["states:StartExecution"] }
  }

  targets = merge([
    for rule_label, rule in var.rules : {
      for label, target in rule.targets : "${rule_label}/${label}" => merge(target, {
        rule     = rule_label
        label    = label
        has_role = target.use_role || local.target_types[target.type].role
      })
    }
  ]...)

  target_arns = {
    for key, target in local.targets : key => target.api_destination == null ? target.arn : aws_cloudwatch_event_api_destination.this[target.api_destination].arn
  }

  permission_ids = {
    for key, target in local.targets : key => "${substr("${local.rendered_name}-${target.rule}-${target.label}", 0, 91)}-${substr(md5(key), 0, 8)}"
  }

  role_targets      = { for key, target in local.targets : key => target if target.has_role }
  needs_target_role = length(local.role_targets) > 0
  role_arn          = var.role == null ? one(module.target_role[*].arn) : var.role.arn

  policy_arns = {
    for key, target in local.role_targets : key => target.type == "api-destination" ? [
      join("/", slice(split("/", local.target_arns[key]), 0, 2)),
      "${join("/", slice(split("/", local.target_arns[key]), 0, 2))}/*",
    ] : [local.target_arns[key]]
  }

  job_definition_arns = [for target in values(local.role_targets) : target.batch.job_definition_arn if target.batch != null]

  indexed_targets = { for index, key in keys(local.role_targets) : index => merge(local.role_targets[key], { arn = local.target_arns[key] }) }

  target_statements = merge(
    {
      for type, settings in local.target_types : replace(title(replace(type, "-", " ")), " ", "") => {
        actions    = settings.actions
        resources  = distinct(flatten([for key, target in local.role_targets : local.policy_arns[key] if target.type == type]))
        conditions = []
      } if length(settings.actions) > 0 && length([for target in values(local.role_targets) : target if target.type == type]) > 0
    },
    {
      for statement in ["Batch"] : statement => {
        actions = ["batch:SubmitJob"]
        resources = concat(
          [for key, target in local.role_targets : target.arn if target.type == "batch"],
          flatten([for arn in local.job_definition_arns : can(regex(":[0-9]+$", arn)) ? [arn] : [arn, "${arn}:*"]]),
        )
        conditions = []
      } if length(local.job_definition_arns) > 0
    },
    {
      for index, target in local.indexed_targets : "RunTask${index}" => {
        actions    = ["ecs:RunTask"]
        resources  = can(regex(":[0-9]+$", target.ecs.task_definition_arn)) ? [target.ecs.task_definition_arn] : [target.ecs.task_definition_arn, "${target.ecs.task_definition_arn}:*"]
        conditions = [{ test = "ArnEquals", variable = "ecs:cluster", values = [target.arn] }]
      } if target.type == "ecs"
    },
    {
      for index, target in local.indexed_targets : "TagTask${index}" => {
        actions    = ["ecs:TagResource"]
        resources  = ["${replace(target.arn, ":cluster/", ":task/")}/*"]
        conditions = [{ test = "StringEquals", variable = "ecs:CreateAction", values = ["RunTask"] }]
      } if target.type == "ecs" && try(length(target.ecs.tags) > 0 || target.ecs.managed_tags || target.ecs.propagate_tags, false)
    },
    {
      for sid, settings in {
        PassRolesToTasks      = { type = "ecs", service = "ecs-tasks.amazonaws.com" }
        PassRolesToAutomation = { type = "ssm-automation", service = "ssm.amazonaws.com" }
        } : sid => {
        actions    = ["iam:PassRole"]
        resources  = distinct(flatten([for target in values(local.role_targets) : target.pass_role_arns if target.type == settings.type]))
        conditions = [{ test = "StringEquals", variable = "iam:PassedToService", values = [settings.service] }]
      } if length(flatten([for target in values(local.role_targets) : target.pass_role_arns if target.type == settings.type])) > 0
    },
    {
      for index, target in local.indexed_targets : "SqlOn${index}" => {
        actions    = ["redshift-data:ExecuteStatement"]
        resources  = [target.arn]
        conditions = []
      } if target.type == "redshift"
    },
    {
      for index, target in local.indexed_targets : "SqlLogin${index}" => {
        actions = [target.redshift.secret_arn != null ? "secretsmanager:GetSecretValue" : target.redshift.db_user != null ? "redshift:GetClusterCredentials" : "redshift-serverless:GetCredentials"]
        resources = target.redshift.secret_arn != null ? [target.redshift.secret_arn] : target.redshift.db_user != null ? [
          "${replace(target.arn, ":cluster:", ":dbuser:")}/${target.redshift.db_user}",
          "${replace(target.arn, ":cluster:", ":dbname:")}/${target.redshift.database}",
        ] : [target.arn]
        conditions = []
      } if target.type == "redshift"
    },
    {
      for index, target in local.indexed_targets : "RunDocument${index}" => {
        actions    = ["ssm:SendCommand"]
        resources  = [join(":", concat(slice(split(":", target.arn), 0, 4), ["*"], slice(split(":", target.arn), 5, 6)))]
        conditions = []
      } if target.type == "run-command"
    },
    {
      for index, target in local.indexed_targets : "RunOnNodes${index}" => {
        actions = ["ssm:SendCommand"]
        resources = length(target.run_command.instance_ids) == 0 ? [
          "arn:${local.partition}:ec2:${local.region}:${local.account_id}:instance/*",
          "arn:${local.partition}:ssm:${local.region}:${local.account_id}:managed-instance/*",
          ] : [
          for id in target.run_command.instance_ids : startswith(id, "mi-") ? "arn:${local.partition}:ssm:${local.region}:${local.account_id}:managed-instance/${id}" : "arn:${local.partition}:ec2:${local.region}:${local.account_id}:instance/${id}"
        ]
        conditions = [for tag, values in target.run_command.instance_tags : { test = "StringEquals", variable = "aws:ResourceTag/${tag}", values = values }]
      } if target.type == "run-command"
    },
    {
      for index, target in local.indexed_targets : "SendMutation${index}" => {
        actions    = ["appsync:GraphQL"]
        resources  = ["${target.appsync.api_arn}/types/Mutation/*"]
        conditions = []
      } if target.type == "appsync"
    },
    {
      for statement in ["UseKeys"] : statement => {
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources  = distinct([for target in values(local.role_targets) : target.kms_key_arn if target.kms_key_arn != null])
        conditions = [{ test = "StringLike", variable = "kms:ViaService", values = [for service in ["events", "kinesis", "secretsmanager", "sns", "sqs"] : "${service}.*.${data.aws_partition.current.dns_suffix}"] }]
      } if length([for target in values(local.role_targets) : target if target.kms_key_arn != null]) > 0
    },
  )

  replicates                 = try(var.global_endpoint.replication, false)
  replication_role_arn       = try(var.global_endpoint.role, null) == null ? one(module.replication_role[*].arn) : var.global_endpoint.role.arn
  full_replication_role_name = "${local.rendered_name}-rules-replication-${terraform_data.region.output}"
  replication_role_name      = length(local.full_replication_role_name) > 64 ? "${substr(local.full_replication_role_name, 0, 58)}-${substr(md5(local.full_replication_role_name), 0, 5)}" : local.full_replication_role_name

  alarm_types = {
    failed_invocations = {
      metric      = "FailedInvocations"
      threshold   = 0
      description = "EventBridge gave up on an event for the rule %s. Look into the dead-letter queue, and check that the target exists and lets EventBridge in."
    }
    dead_letter_messages = {
      metric      = "InvocationsSentToDlq"
      threshold   = 0
      description = "An event of the rule %s is in the dead-letter queue. Read ERROR_CODE in the message, fix the target, and send the event again."
    }
    lost_events = {
      metric      = "InvocationsFailedToBeSentToDlq"
      threshold   = 0
      description = "An event of the rule %s is lost: the dead-letter queue refused it. Check that the policy of the queue and of its key allow events.amazonaws.com."
    }
    invocations = {
      metric      = "Invocations"
      threshold   = null
      description = "The rule %s calls its targets more often than normal. Check if a target makes an event that starts the same rule again."
    }
  }

  rule_alarms = merge([
    for label, rule in var.rules : {
      for type, settings in local.alarm_types : "${label}_${type}" => merge(settings, { rule = label })
      if !contains(["dead_letter_messages", "lost_events"], type) || anytrue([for target in values(rule.targets) : target.dead_letter_queue != null])
    }
  ]...)

  alarms = {
    for key, alarm in local.rule_alarms : key => {
      description         = format(alarm.description, "${local.rendered_name}-${alarm.rule}")
      namespace           = "AWS/Events"
      metric_name         = alarm.metric
      dimensions          = merge(local.bus_name == "default" ? {} : { EventBusName = local.bus_name }, { RuleName = aws_cloudwatch_event_rule.this[alarm.rule].name })
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
