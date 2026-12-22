locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  function_name = local.rendered_name

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id

  # The checked key ARN (also when the caller passed a key ID).
  kms_key_arn = data.aws_kms_key.this.arn

  # Built from the naming formula so that policies are known at plan and do not depend on the
  # function or log group they describe.
  function_arn   = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.function_name}"
  log_group_name = "/aws/lambda/${local.function_name}"
  log_group_arn  = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}"

  arn_patterns = {
    sqs             = "^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:([A-Za-z0-9_-]{1,80}|[A-Za-z0-9_-]{1,75}\\.fifo)$"
    sns             = "^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$"
    dynamodb_stream = "^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}/stream/[0-9A-Za-z:._-]+$"
    kinesis_stream  = "^arn:aws[a-z-]*:kinesis:[a-z0-9-]+:[0-9]{12}:stream/[A-Za-z0-9_.-]{1,128}$"
    lambda_function = "^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:(\\$LATEST|[A-Za-z0-9_-]{1,128}))?$"
    event_bus       = "^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[A-Za-z0-9._/-]{1,256}$"
    kms_key         = "^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f-]{36})$"
    iam_role        = "^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$"
  }

  reserved_environment_keys = [
    "_HANDLER", "_X_AMZN_TRACE_ID", "AWS_DEFAULT_REGION", "AWS_REGION", "AWS_EXECUTION_ENV", "AWS_LAMBDA_FUNCTION_NAME",
    "AWS_LAMBDA_FUNCTION_MEMORY_SIZE", "AWS_LAMBDA_FUNCTION_VERSION", "AWS_LAMBDA_INITIALIZATION_TYPE", "AWS_LAMBDA_LOG_GROUP_NAME",
    "AWS_LAMBDA_LOG_STREAM_NAME", "AWS_ACCESS_KEY", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN",
    "AWS_LAMBDA_RUNTIME_API", "LAMBDA_TASK_ROOT", "LAMBDA_RUNTIME_DIR", "AWS_LAMBDA_MAX_CONCURRENCY", "AWS_LAMBDA_METADATA_API",
    "AWS_LAMBDA_METADATA_TOKEN",
  ]

  reserved_policy_names = ["logs", "vpc", "tracing", "event_sources", "failure_destination", "async_success", "ecr_pull", "durable"]

  package_type = var.package.image_uri == null ? "Zip" : "Image"

  # <account>.dkr.ecr.<region>.amazonaws.com[.cn]/<repository>[:tag|@digest]; null when the URI does
  # not parse (the package validation reports it).
  image_parts = var.package.image_uri == null ? null : try(regex("^([0-9]{12})\\.dkr\\.ecr\\.([a-z0-9-]+)\\.amazonaws\\.com(?:\\.cn)?/([^:@]+)", var.package.image_uri), null)
  image = local.image_parts == null ? null : {
    account    = local.image_parts[0]
    region     = local.image_parts[1]
    repository = local.image_parts[2]
  }

  # Stream defaults are applied here, not in the variable type, so that a stream-only field set on
  # an SQS source can be rejected.
  event_sources = {
    for key, source in var.event_sources : key => {
      type                               = can(regex(local.arn_patterns.sqs, source.arn)) ? "sqs" : can(regex(local.arn_patterns.dynamodb_stream, source.arn)) ? "dynamodb" : "kinesis"
      arn                                = source.arn
      enabled                            = source.enabled
      batch_size                         = source.batch_size
      maximum_batching_window_in_seconds = source.maximum_batching_window_in_seconds
      filter_patterns                    = source.filter_patterns
      report_batch_item_failures         = source.report_batch_item_failures
      metrics                            = source.metrics
      maximum_concurrency                = source.maximum_concurrency
      kms_key_arn                        = source.kms_key_arn != null ? source.kms_key_arn : can(regex(local.arn_patterns.dynamodb_stream, source.arn)) ? null : local.kms_key_arn
      stream                             = !can(regex(local.arn_patterns.sqs, source.arn))
      starting_position                  = can(regex(local.arn_patterns.sqs, source.arn)) ? null : source.starting_position != null ? source.starting_position : "TRIM_HORIZON"
      starting_position_timestamp        = source.starting_position_timestamp
      bisect_batch_on_function_error     = can(regex(local.arn_patterns.sqs, source.arn)) ? null : source.bisect_batch_on_function_error != null ? source.bisect_batch_on_function_error : true
      maximum_retry_attempts             = can(regex(local.arn_patterns.sqs, source.arn)) ? null : source.maximum_retry_attempts != null ? source.maximum_retry_attempts : 5
      maximum_record_age_in_seconds      = can(regex(local.arn_patterns.sqs, source.arn)) ? null : source.maximum_record_age_in_seconds != null ? source.maximum_record_age_in_seconds : 86400
      parallelization_factor             = source.parallelization_factor
      tumbling_window_in_seconds         = source.tumbling_window_in_seconds
      on_failure_destination_arn         = can(regex(local.arn_patterns.sqs, source.arn)) ? null : source.on_failure_destination_arn != null ? source.on_failure_destination_arn : try(var.failure_destination.arn, null)
    }
  }

  stream_source_keys = [for key, source in local.event_sources : key if source.stream]

  # Every ARN input, for the partition precondition (V52).
  arn_inputs = [
    for arn in concat(
      [for source in values(var.event_sources) : source.arn],
      [for source in values(var.event_sources) : source.kms_key_arn],
      [for source in values(var.event_sources) : source.on_failure_destination_arn],
      var.failure_destination == null ? [] : [var.failure_destination.arn, var.failure_destination.kms_key_arn],
      [var.async_invoke.on_success_arn, var.code_signing_config_arn, var.permissions_boundary_arn],
      var.function.layers,
      var.function.file_system == null ? [] : [var.function.file_system.access_point_arn],
      var.function.runtime_management == null ? [] : [var.function.runtime_management.runtime_version_arn],
      var.capacity_provider == null ? [] : [var.capacity_provider.arn],
      values(var.role.managed_policy_arns),
      [for invoker in values(var.invokers) : invoker.source_arn],
      [for invoker in values(var.invokers) : invoker.principal if startswith(invoker.principal, "arn:")],
      [for principal in var.function_url.invoker_arns : principal if startswith(principal, "arn:")],
    ) : arn if arn != null
  ]

  # Execution role policies. One policy per concern; resources are exact ARNs except where AWS
  # requires "*" (README, section "Resources with *").
  policy_logs = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "LogDelivery"
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${local.log_group_arn}:*"
    }]
  })

  policy_vpc = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "VpcNetworkInterfaces"
      Effect = "Allow"
      Action = [
        "ec2:CreateNetworkInterface",
        "ec2:DescribeNetworkInterfaces",
        "ec2:DescribeSubnets",
        "ec2:DeleteNetworkInterface",
        "ec2:AssignPrivateIpAddresses",
        "ec2:UnassignPrivateIpAddresses",
      ]
      Resource = "*"
    }]
  })

  policy_tracing = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "XRayWrite"
      Effect   = "Allow"
      Action   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
      Resource = "*"
    }]
  })

  event_source_actions = {
    sqs      = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    dynamodb = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]
    kinesis  = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
  }

  policy_event_sources = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      flatten([
        for key, source in local.event_sources : concat(
          [{
            Sid      = "Source${key}"
            Effect   = "Allow"
            Action   = local.event_source_actions[source.type]
            Resource = source.arn
          }],
          source.kms_key_arn == null ? [] : [{
            Sid      = "Source${key}Key"
            Effect   = "Allow"
            Action   = ["kms:Decrypt"]
            Resource = source.kms_key_arn
          }],
        )
      ]),
      anytrue([for source in values(local.event_sources) : source.type == "dynamodb"]) ? [{
        Sid      = "DynamodbListStreams"
        Effect   = "Allow"
        Action   = ["dynamodb:ListStreams"]
        Resource = "*"
      }] : [],
    )
  })

  # The async failure destination and every stream on-failure destination.
  failure_destination_arns = distinct(concat(
    var.failure_destination == null ? [] : [var.failure_destination.arn],
    [for key in local.stream_source_keys : local.event_sources[key].on_failure_destination_arn if local.event_sources[key].on_failure_destination_arn != null],
  ))
  failure_destination_kms_key_arn = try(coalesce(var.failure_destination.kms_key_arn, local.kms_key_arn), local.kms_key_arn)

  policy_failure_destination = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      length([for arn in local.failure_destination_arns : arn if can(regex(local.arn_patterns.sqs, arn))]) == 0 ? [] : [{
        Sid      = "FailureQueues"
        Effect   = "Allow"
        Action   = ["sqs:SendMessage"]
        Resource = [for arn in local.failure_destination_arns : arn if can(regex(local.arn_patterns.sqs, arn))]
      }],
      length([for arn in local.failure_destination_arns : arn if can(regex(local.arn_patterns.sns, arn))]) == 0 ? [] : [{
        Sid      = "FailureTopics"
        Effect   = "Allow"
        Action   = ["sns:Publish"]
        Resource = [for arn in local.failure_destination_arns : arn if can(regex(local.arn_patterns.sns, arn))]
      }],
      [{
        Sid      = "FailureDestinationKey"
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = local.failure_destination_kms_key_arn
      }],
    )
  })

  success_destination_type = var.async_invoke.on_success_arn == null ? null : (
    can(regex(local.arn_patterns.sqs, var.async_invoke.on_success_arn)) ? "sqs" :
    can(regex(local.arn_patterns.sns, var.async_invoke.on_success_arn)) ? "sns" :
    can(regex(local.arn_patterns.lambda_function, var.async_invoke.on_success_arn)) ? "lambda" : "event_bus"
  )

  success_destination_actions = {
    sqs       = ["sqs:SendMessage"]
    sns       = ["sns:Publish"]
    lambda    = ["lambda:InvokeFunction"]
    event_bus = ["events:PutEvents"]
  }

  policy_async_success = local.success_destination_type == null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid      = "SuccessDestination"
        Effect   = "Allow"
        Action   = local.success_destination_actions[local.success_destination_type]
        Resource = var.async_invoke.on_success_arn
      }],
      contains(["sqs", "sns"], local.success_destination_type) ? [{
        Sid      = "SuccessDestinationKey"
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = local.kms_key_arn
      }] : [],
    )
  })

  policy_ecr_pull = local.image == null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "EcrPull"
      Effect   = "Allow"
      Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Resource = "arn:${local.partition}:ecr:${local.image.region}:${local.image.account}:repository/${local.image.repository}"
    }]
  })

  # An unqualified function ARN never matches a durable execution ARN, hence the :* suffix.
  policy_durable = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "DurableExecution"
      Effect   = "Allow"
      Action   = ["lambda:CheckpointDurableExecution", "lambda:GetDurableExecutionState"]
      Resource = "${local.function_arn}:*"
    }]
  })

  generated_policies = {
    for name, policy in {
      logs                = local.policy_logs
      vpc                 = var.network == null ? null : local.policy_vpc
      tracing             = var.function.tracing_mode == "Active" ? local.policy_tracing : null
      event_sources       = length(var.event_sources) == 0 ? null : local.policy_event_sources
      failure_destination = length(local.failure_destination_arns) == 0 ? null : local.policy_failure_destination
      async_success       = local.policy_async_success
      ecr_pull            = local.policy_ecr_pull
      durable             = var.function.durable == null ? null : local.policy_durable
    } : name => policy if policy != null
  }

  inline_policies       = merge(var.role.inline_policies, local.generated_policies)
  role_trusted_services = ["lambda.amazonaws.com"]

  function_url_permissions = !var.function_url.create ? {} : var.function_url.authorization_type == "NONE" ? {
    "url-public" = {
      statement_id             = "UrlInvokePublic"
      action                   = "lambda:InvokeFunctionUrl"
      principal                = "*"
      function_url_auth_type   = "NONE"
      invoked_via_function_url = null
    }
    "invoke-public" = {
      statement_id             = "UrlInvokeFunctionPublic"
      action                   = "lambda:InvokeFunction"
      principal                = "*"
      function_url_auth_type   = null
      invoked_via_function_url = true
    }
    } : merge(
    {
      for principal in var.function_url.invoker_arns : "url-${principal}" => {
        statement_id             = "UrlInvoke${substr(sha1(principal), 0, 12)}"
        action                   = "lambda:InvokeFunctionUrl"
        principal                = principal
        function_url_auth_type   = "AWS_IAM"
        invoked_via_function_url = null
      }
    },
    {
      for principal in var.function_url.invoker_arns : "invoke-${principal}" => {
        statement_id             = "UrlInvokeFunction${substr(sha1(principal), 0, 12)}"
        action                   = "lambda:InvokeFunction"
        principal                = principal
        function_url_auth_type   = null
        invoked_via_function_url = true
      }
    },
  )

  invoke_configs = merge({ latest = true }, var.alias.create ? { alias = true } : {})

  alarm_keys = ["errors", "throttles", "duration", "async_events_dropped", "destination_delivery_failures", "recursive_invocations_dropped", "iterator_age", "concurrent_executions"]

  alarm_present = {
    errors                        = true
    throttles                     = true
    duration                      = true
    async_events_dropped          = true
    destination_delivery_failures = var.failure_destination != null || var.async_invoke.on_success_arn != null || length(local.stream_source_keys) > 0
    recursive_invocations_dropped = var.function.recursive_loop == "Terminate"
    iterator_age                  = length(local.stream_source_keys) > 0
    concurrent_executions         = var.function.reserved_concurrent_executions >= 1
  }

  alarm_default_thresholds = {
    errors                        = 1
    throttles                     = 1
    duration                      = floor(0.8 * var.function.timeout * 1000)
    async_events_dropped          = 1
    destination_delivery_failures = 1
    recursive_invocations_dropped = 1
    iterator_age                  = 300000
    concurrent_executions         = ceil(0.8 * max(var.function.reserved_concurrent_executions, 1))
  }

  alarm_definitions = {
    errors = {
      metric_name        = "Errors"
      statistic          = "Sum"
      extended_statistic = null
      description        = "Lambda function ${local.function_name} returned errors. Check the log group ${local.log_group_name} and the failure destination."
    }
    throttles = {
      metric_name        = "Throttles"
      statistic          = "Sum"
      extended_statistic = null
      description        = "Lambda function ${local.function_name} was throttled. Raise reserved concurrency or check the account concurrency quota."
    }
    duration = {
      metric_name        = "Duration"
      statistic          = null
      extended_statistic = "p95"
      description        = "Lambda function ${local.function_name} p95 duration is near its timeout. Raise the timeout or memory, or fix the slow dependency (Duration excludes cold start)."
    }
    async_events_dropped = {
      metric_name        = "AsyncEventsDropped"
      statistic          = "Sum"
      extended_statistic = null
      description        = "Lambda function ${local.function_name} discarded asynchronous events after retries or maximum age. Inspect the failure destination, and check for reserved concurrency 0."
    }
    destination_delivery_failures = {
      metric_name        = "DestinationDeliveryFailures"
      statistic          = "Sum"
      extended_statistic = null
      description        = "Lambda function ${local.function_name} could not deliver to a destination. Check the execution role permissions, FIFO destinations, size limits and the destination key policy."
    }
    recursive_invocations_dropped = {
      metric_name        = "RecursiveInvocationsDropped"
      statistic          = "Sum"
      extended_statistic = null
      description        = "Lambda stopped a recursive loop through function ${local.function_name}. Inspect its triggers and destinations."
    }
    iterator_age = {
      metric_name        = "IteratorAge"
      statistic          = "Maximum"
      extended_statistic = null
      description        = "Stream consumer ${local.function_name} is behind. Check function errors, parallelization_factor and the stream shard count."
    }
    concurrent_executions = {
      metric_name        = "ConcurrentExecutions"
      statistic          = "Maximum"
      extended_statistic = null
      description        = "Lambda function ${local.function_name} is near its reserved concurrency. Raise reserved_concurrent_executions or find the traffic source."
    }
  }

  alarms = {
    for key, alarm in local.alarm_definitions : key => {
      description         = alarm.description
      namespace           = "AWS/Lambda"
      metric_name         = alarm.metric_name
      dimensions          = { FunctionName = local.function_name }
      statistic           = alarm.statistic
      extended_statistic  = alarm.extended_statistic
      period              = 300
      evaluation_periods  = 1
      threshold           = lookup(var.alarms.thresholds, key, local.alarm_default_thresholds[key])
      comparison_operator = "GreaterThanOrEqualToThreshold"
      treat_missing_data  = "notBreaching"
    } if local.alarm_present[key] && !contains(var.alarms.disabled, key)
  }
}
