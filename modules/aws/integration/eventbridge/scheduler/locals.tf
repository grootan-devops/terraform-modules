locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition
  group_arn     = "arn:${local.partition}:scheduler:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:schedule-group/${local.rendered_name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  # jsonencode writes < and > as \u003c and \u003e, and AWS does not find its placeholders then.
  inputs = { for label, schedule in var.schedules : label => schedule.target.input == null ? null : replace(schedule.target.input, "/\\\\u003c(aws\\.scheduler\\.[a-z-]+)\\\\u003e/", "<$1>") }

  target_types = {
    codebuild          = { arn = "codebuild:[a-z0-9-]+:[0-9]{12}:project/[A-Za-z0-9_-]+", actions = ["codebuild:StartBuild"] }
    codepipeline       = { arn = "codepipeline:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9.@_-]+", actions = ["codepipeline:StartPipelineExecution"] }
    ecs                = { arn = "ecs:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]+", actions = [] }
    event-bus          = { arn = "events:[a-z0-9-]+:[0-9]{12}:event-bus/[A-Za-z0-9/_.-]+", actions = ["events:PutEvents"] }
    firehose           = { arn = "firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/[A-Za-z0-9_.-]+", actions = ["firehose:PutRecord"] }
    kinesis            = { arn = "kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]+", actions = ["kinesis:PutRecord"] }
    lambda             = { arn = "lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_-]+)?", actions = ["lambda:InvokeFunction"] }
    sagemaker-pipeline = { arn = "sagemaker:[a-z0-9-]+:[0-9]{12}:pipeline/[A-Za-z0-9-]+", actions = ["sagemaker:StartPipelineExecution"] }
    sns                = { arn = "sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+", actions = ["sns:Publish"] }
    sqs                = { arn = "sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]+([.]fifo)?", actions = ["sqs:SendMessage"] }
    step-functions     = { arn = "states:[a-z0-9-]+:[0-9]{12}:stateMachine:[^ ]+", actions = ["states:StartExecution"] }
    universal          = { arn = "none", actions = [] }
  }

  target_arns = {
    for label, schedule in var.schedules : label => schedule.target.universal == null ? schedule.target.arn : "arn:${local.partition}:scheduler:::aws-sdk:${schedule.target.universal.service}:${schedule.target.universal.action}"
  }

  indexed_schedules = { for index, label in keys(var.schedules) : index => merge(var.schedules[label], { label = label }) }
  task_role_arns    = distinct(flatten([for schedule in values(var.schedules) : schedule.target.pass_role_arns if schedule.target.type == "ecs"]))
  dead_letter_arns  = distinct([for schedule in values(var.schedules) : schedule.dead_letter_queue.arn if schedule.dead_letter_queue != null])

  message_key_arns = distinct(concat(
    [for schedule in values(var.schedules) : schedule.target.kms_key_arn if schedule.target.kms_key_arn != null],
    [for schedule in values(var.schedules) : schedule.dead_letter_queue.kms_key_arn if try(schedule.dead_letter_queue.kms_key_arn, null) != null],
  ))

  role_statements = merge(
    {
      for type, settings in local.target_types : replace(title(replace(type, "-", " ")), " ", "") => {
        actions    = settings.actions
        resources  = distinct([for label, schedule in var.schedules : local.target_arns[label] if schedule.target.type == type])
        conditions = []
      } if length(settings.actions) > 0 && length([for schedule in values(var.schedules) : schedule if schedule.target.type == type]) > 0
    },
    {
      for index, schedule in local.indexed_schedules : "RunTask${index}" => {
        actions    = ["ecs:RunTask"]
        resources  = can(regex(":[0-9]+$", schedule.target.ecs.task_definition_arn)) ? [schedule.target.ecs.task_definition_arn] : [schedule.target.ecs.task_definition_arn, "${schedule.target.ecs.task_definition_arn}:*"]
        conditions = [{ test = "ArnEquals", variable = "ecs:cluster", values = [schedule.target.arn] }]
      } if schedule.target.type == "ecs"
    },
    {
      for index, schedule in local.indexed_schedules : "TagTask${index}" => {
        actions    = ["ecs:TagResource"]
        resources  = ["${replace(schedule.target.arn, ":cluster/", ":task/")}/*"]
        conditions = [{ test = "StringEquals", variable = "ecs:CreateAction", values = ["RunTask"] }]
      } if schedule.target.type == "ecs" && try(length(schedule.target.ecs.tags) > 0 || schedule.target.ecs.managed_tags || schedule.target.ecs.propagate_tags, false)
    },
    {
      for sid in ["PassRolesToTasks"] : sid => {
        actions    = ["iam:PassRole"]
        resources  = local.task_role_arns
        conditions = [{ test = "StringEquals", variable = "iam:PassedToService", values = ["ecs-tasks.amazonaws.com"] }]
      } if length(local.task_role_arns) > 0
    },
    {
      for index, schedule in local.indexed_schedules : "CallApi${index}" => {
        actions    = schedule.target.universal.iam_actions
        resources  = schedule.target.universal.iam_resources
        conditions = []
      } if schedule.target.type == "universal"
    },
    {
      for index, schedule in local.indexed_schedules : "PassRole${index}" => {
        actions    = ["iam:PassRole"]
        resources  = schedule.target.pass_role_arns
        conditions = []
      } if schedule.target.type == "universal" && length(schedule.target.pass_role_arns) > 0
    },
    {
      for sid in ["SendToDeadLetterQueues"] : sid => {
        actions    = ["sqs:SendMessage"]
        resources  = local.dead_letter_arns
        conditions = []
      } if local.has_queues
    },
    {
      for sid in ["ReadInputs"] : sid => {
        actions    = ["kms:Decrypt"]
        resources  = [var.kms_key_arn]
        conditions = [{ test = "ArnLike", variable = "kms:EncryptionContext:aws:scheduler:schedule:arn", values = ["${replace(local.group_arn, ":schedule-group/", ":schedule/")}/*"] }]
      } if var.encryption == "customer_key" && length(var.schedules) > 0
    },
    {
      for sid in ["UseMessageKeys"] : sid => {
        actions    = ["kms:Decrypt", "kms:GenerateDataKey"]
        resources  = local.message_key_arns
        conditions = [{ test = "StringLike", variable = "kms:ViaService", values = [for service in ["kinesis", "sns", "sqs"] : "${service}.*.${data.aws_partition.current.dns_suffix}"] }]
      } if length(local.message_key_arns) > 0
    },
  )

  role_arn = var.role == null ? one(module.role[*].arn) : var.role.arn

  has_queues = anytrue([for schedule in values(var.schedules) : schedule.dead_letter_queue != null])

  alarm_types = {
    dropped_invocations = {
      metric      = "InvocationDroppedCount"
      queue       = false
      description = "EventBridge Scheduler gave up on a run of the group %s, after all retries. Look into the dead-letter queue for the error, fix the target, and start the work by hand."
    }
    target_errors = {
      metric      = "TargetErrorCount"
      queue       = false
      description = "A target of the group %s returned an error. Check that it exists, that the input fits, and that the role may call it."
    }
    throttled_invocations = {
      metric      = "InvocationThrottleCount"
      queue       = false
      description = "Runs of the group %s wait, because the account starts more schedules than its quota allows. Use flexible_window_minutes, or raise the quota."
    }
    dead_letter_messages = {
      metric      = "InvocationsSentToDeadLetterCount"
      queue       = true
      description = "A failed run of the group %s is in the dead-letter queue. Read ERROR_CODE and ERROR_MESSAGE in the message."
    }
    lost_runs = {
      metric      = "InvocationsFailedToBeSentToDeadLetterCount"
      queue       = true
      description = "A failed run of the group %s is lost: the dead-letter queue refused it. Check that the queue exists and that its key allows the role."
    }
  }

  alarms = {
    for key, alarm in local.alarm_types : key => {
      description         = format(alarm.description, local.rendered_name)
      namespace           = "AWS/Scheduler"
      metric_name         = alarm.metric
      dimensions          = { ScheduleGroup = aws_scheduler_schedule_group.this.name }
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 0)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (!alarm.queue || local.has_queues)
  }
}
