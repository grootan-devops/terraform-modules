locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  tags = merge(var.tags, {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  })

  role_arn = var.role == null ? one(module.pipe_role[*].arn) : var.role.arn

  source_arn  = var.event_source.arn == null ? "" : var.event_source.arn
  source_type = var.event_source.arn == null ? "self_managed_kafka" : split(":", var.event_source.arn)[2]

  enrichment_type = var.enrichment == null ? "none" : split(":", var.enrichment.arn)[2]

  target_type = split(":", var.target.arn)[2] == "events" ? split("/", split(":", var.target.arn)[5])[0] : split(":", var.target.arn)[2]

  target_batch_sizes = {
    sqs       = 10
    sns       = 10
    event-bus = 10
    kinesis   = 500
    firehose  = 500
    logs      = 10000
    lambda    = 10000
    states    = 10000
  }

  max_batch_size = min(lookup(local.target_batch_sizes, local.target_type, 1), contains(["none", "lambda", "states"], local.enrichment_type) ? 10000 : 1)
  batch_size     = var.event_source.batch_size == null ? min(local.source_type == "sqs" ? 10 : 100, local.max_batch_size) : var.event_source.batch_size

  wait_for_result = var.target.wait_for_result == null ? local.target_type == "lambda" : var.target.wait_for_result
  invocation_type = local.wait_for_result ? "REQUEST_RESPONSE" : "FIRE_AND_FORGET"

  target_has_parameters = anytrue([
    var.target.template != null,
    var.target.message_group_id != null,
    var.target.partition_key != null,
    contains(["lambda", "states"], local.target_type),
    var.target.event != null,
    var.target.log != null,
    var.target.http != null,
    var.target.task != null,
    var.target.job != null,
    var.target.sql != null,
    length(var.target.pipeline_parameters) > 0,
  ])

  network_rights = {
    actions  = ["ec2:CreateNetworkInterface", "ec2:DeleteNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets", "ec2:DescribeVpcs"]
    resource = "*"
  }

  poller_log_rights = {
    actions  = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
    resource = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:*"
  }

  source_rights = {
    sqs = [{ actions = ["sqs:DeleteMessage", "sqs:GetQueueAttributes", "sqs:ReceiveMessage"], resource = local.source_arn }]

    kinesis = [
      { actions = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"], resource = local.source_arn },
      { actions = ["kinesis:SubscribeToShard"], resource = "${local.source_arn}/consumer/*" },
      { actions = ["kinesis:ListStreams"], resource = "*" },
    ]

    dynamodb = [
      { actions = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"], resource = local.source_arn },
      { actions = ["dynamodb:ListStreams"], resource = "*" },
    ]

    mq = [
      { actions = ["mq:DescribeBroker"], resource = local.source_arn },
      local.network_rights,
      local.poller_log_rights,
    ]

    kafka = concat(
      [
        { actions = ["kafka:DescribeClusterV2"], resource = local.source_arn },
        { actions = ["kafka:GetBootstrapBrokers"], resource = "*" },
        local.network_rights,
        local.poller_log_rights,
      ],
      [
        for right in [
          { actions = ["kafka-cluster:Connect", "kafka-cluster:DescribeClusterDynamicConfiguration"], resource = local.source_arn },
          { actions = ["kafka-cluster:DescribeTopic", "kafka-cluster:ReadData"], resource = "${replace(local.source_arn, ":cluster/", ":topic/")}/${try(var.event_source.kafka.topic, "")}" },
          { actions = ["kafka-cluster:AlterGroup", "kafka-cluster:DescribeGroup"], resource = "${replace(local.source_arn, ":cluster/", ":group/")}/${try(coalesce(var.event_source.kafka.consumer_group_id), "*")}" },
        ] : right if var.event_source.login == null
      ],
    )

    self_managed_kafka = concat([local.poller_log_rights], [for subnets in [try(var.event_source.kafka.subnet_ids, [])] : local.network_rights if length(subnets) > 0])
  }

  secret_arns = [
    for arn in [try(var.event_source.login.secret_arn, null), try(var.event_source.kafka.ca_secret_arn, null), try(var.target.sql.secret_arn, null)] : arn if arn != null
  ]

  enrichment_actions = {
    lambda      = "lambda:InvokeFunction"
    states      = "states:StartSyncExecution"
    execute-api = "execute-api:Invoke"
    events      = "events:InvokeApiDestination"
  }

  target_rights = {
    sqs                 = [{ actions = ["sqs:SendMessage"], resource = var.target.arn }]
    sns                 = [{ actions = ["sns:Publish"], resource = var.target.arn }]
    lambda              = [{ actions = ["lambda:InvokeFunction"], resource = var.target.arn }]
    states              = [{ actions = [local.wait_for_result ? "states:StartSyncExecution" : "states:StartExecution"], resource = var.target.arn }]
    kinesis             = [{ actions = ["kinesis:PutRecords"], resource = var.target.arn }]
    firehose            = [{ actions = ["firehose:PutRecordBatch"], resource = var.target.arn }]
    event-bus           = [{ actions = ["events:PutEvents"], resource = var.target.arn }]
    api-destination     = [{ actions = ["events:InvokeApiDestination"], resource = var.target.arn }]
    execute-api         = [{ actions = ["execute-api:Invoke"], resource = var.target.arn }]
    logs                = [{ actions = ["logs:CreateLogStream", "logs:PutLogEvents"], resource = "${trimsuffix(var.target.arn, ":*")}:*" }]
    batch               = [for arn in [var.target.arn, try(var.target.job.job_definition_arn, "")] : { actions = ["batch:SubmitJob"], resource = can(regex(":job-definition/[^:]+$", arn)) ? "${arn}:*" : arn }]
    redshift            = [{ actions = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], resource = var.target.arn }]
    redshift-serverless = [{ actions = ["redshift-data:BatchExecuteStatement", "redshift-data:ExecuteStatement"], resource = var.target.arn }]
    sagemaker           = [{ actions = ["sagemaker:StartPipelineExecution"], resource = var.target.arn }]
    ecs                 = []
  }

  rights = concat(
    local.source_rights[local.source_type],
    [for right in [{ type = local.enrichment_type, resource = try(var.enrichment.arn, "") }] : { actions = [local.enrichment_actions[right.type]], resource = right.resource } if right.type != "none"],
    local.target_rights[local.target_type],
    [for arn in local.secret_arns : { actions = ["secretsmanager:GetSecretValue"], resource = arn }],
    [for queue in [try(var.event_source.stream.dead_letter_queue, null)] : { actions = [startswith(queue.arn, "arn:${data.aws_partition.current.partition}:sns:") ? "sns:Publish" : "sqs:SendMessage"], resource = queue.arn } if queue != null],
    [for arn in data.aws_kms_key.this[*].arn : { actions = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"], resource = arn }],
    [for arn in values(var.connected_kms_key_arns) : { actions = ["kms:Decrypt", "kms:GenerateDataKey"], resource = arn }],
  )

  task_statements = flatten([
    for task in [var.target.task] : concat([
      {
        Effect    = "Allow"
        Action    = ["ecs:RunTask"]
        Resource  = [can(regex(":task-definition/[^:]+$", task.task_definition_arn)) ? "${task.task_definition_arn}:*" : task.task_definition_arn]
        Condition = { ArnEquals = { "ecs:cluster" = var.target.arn } }
      },
      ], [
      for tagged in [task.propagate_tags || task.managed_tags] : {
        Effect    = "Allow"
        Action    = ["ecs:TagResource"]
        Resource  = ["${replace(var.target.arn, ":cluster/", ":task/")}/*"]
        Condition = { StringEquals = { "ecs:CreateAction" = "RunTask" } }
      } if tagged
      ], [
      for arns in [values(task.role_arns)] : {
        Effect    = "Allow"
        Action    = ["iam:PassRole"]
        Resource  = arns
        Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } }
      } if length(arns) > 0
    ]) if task != null
  ])

  role_statements = concat(
    [for resource, actions in { for right in local.rights : right.resource => right.actions... } : { Effect = "Allow", Action = sort(distinct(flatten(actions))), Resource = resource }],
    local.task_statements,
  )

  alarm_metrics = {
    failed = {
      metric_name = "ExecutionFailed"
      description = "The pipe ${local.rendered_name} fails. Look at StateReason of the pipe, turn on pipe_logs, and check the role, the enrichment and the target."
    }

    partially_failed = {
      metric_name = "ExecutionPartiallyFailed"
      description = "The target of the pipe ${local.rendered_name} refuses a part of the events. Turn on pipe_logs and look at the answer of the target."
    }

    throttled = {
      metric_name = "ExecutionThrottled"
      description = "The pipe ${local.rendered_name} is throttled. Look at the quota for concurrent pipe executions of the account, or use larger batches."
    }

    timeout = {
      metric_name = "ExecutionTimeout"
      description = "The pipe ${local.rendered_name} runs longer than 5 minutes. Use smaller batches, or make the enrichment and the target faster."
    }
  }

  alarms = {
    for key, metric in local.alarm_metrics : key => {
      description         = metric.description
      namespace           = "AWS/EventBridge/Pipes"
      metric_name         = metric.metric_name
      dimensions          = { PipeName = aws_pipes_pipe.this.name }
      statistic           = "Sum"
      period              = 300
      evaluation_periods  = 1
      comparison_operator = "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, 0)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key)
  }
}
