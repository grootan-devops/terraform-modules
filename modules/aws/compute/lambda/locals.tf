locals {
  name       = coalesce(var.function_name, "${var.application}-${var.environment}-${var.name}")
  short_name = length(local.name) <= 40 ? local.name : "${substr(local.name, 0, 31)}-${substr(sha256(local.name), 0, 8)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id   = data.aws_caller_identity.current.account_id
  partition    = data.aws_partition.current.partition
  region       = data.aws_region.current.region
  function_arn = "arn:${local.partition}:lambda:${local.region}:${local.account_id}:function:${local.name}"
  aws_policy   = "arn:${local.partition}:iam::aws:policy"
  kms_key_arn  = one(data.aws_kms_key.this[*].arn)

  pipeline  = var.code.managed_by == "pipeline"
  managed   = var.capacity_provider != null
  function  = one(concat(aws_lambda_function.pipeline, aws_lambda_function.terraform))
  alias     = one(concat(aws_lambda_alias.pipeline, aws_lambda_alias.terraform))
  qualifier = local.managed ? null : local.alias.name
  target    = local.managed ? local.function.arn : local.alias.arn

  scales          = var.provisioned_concurrency != null && var.provisioned_scaling != null
  replaces_groups = var.network == null ? false : length(var.network.security_group_ids_on_destroy) > 0

  zip     = var.code.image == null
  starter = local.zip && var.code.file == null && var.code.s3 == null
  handler = local.zip ? coalesce(var.handler, startswith(coalesce(var.runtime, "none"), "nodejs") ? "index.handler" : "lambda_function.handler") : null

  starter_file     = local.starter ? regex("^(.*)\\.[^.]+$", local.handler)[0] : null
  starter_function = local.starter ? regex("[^.]+$", local.handler) : null
  file             = local.starter ? data.archive_file.starter[0].output_path : var.code.file

  layers = concat(
    [for label in sort(keys(var.layers)) : aws_lambda_layer_version.this[label].arn],
    var.layer_arns,
    var.insights_layer_arn[*],
    var.application_signals_layer_arn[*],
  )

  environment_variables = merge(
    var.application_signals_layer_arn == null ? {} : { AWS_LAMBDA_EXEC_WRAPPER = "/opt/otel-instrument" },
    var.environment_variables,
  )

  layer_shares = merge([
    for label, layer in var.layers : merge(
      { for account in layer.accounts : "${label}/${account}" => { label = label, principal = account, organization_id = null } },
      { for id in ["organization"] : "${label}/${id}" => { label = label, principal = "*", organization_id = layer.organization_id } if layer.organization_id != null },
    )
  ]...)

  event_sources = {
    for label, source in var.event_sources : label => merge(source, {
      stream           = contains(["dynamodb", "kinesis"], source.type)
      kafka            = contains(["msk", "kafka"], source.type)
      partial_failures = coalesce(source.partial_failures, contains(["sqs", "dynamodb", "kinesis"], source.type))
      start            = contains(["sqs", "mq"], source.type) ? null : coalesce(source.start, "TRIM_HORIZON")
      login            = source.type == "msk" ? coalesce(source.login, "IAM") : contains(["mq", "documentdb"], source.type) ? "BASIC_AUTH" : source.login
      split_on_error   = contains(["dynamodb", "kinesis"], source.type) ? coalesce(source.split_on_error, true) : source.split_on_error
      retries          = contains(["dynamodb", "kinesis"], source.type) ? coalesce(source.retries, source.on_failure == null ? -1 : 5) : contains(["msk", "kafka"], source.type) && source.pollers != null ? coalesce(source.retries, -1) : null
      max_age_seconds  = contains(["dynamodb", "kinesis"], source.type) || (contains(["msk", "kafka"], source.type) && source.pollers != null) ? coalesce(source.max_age_seconds, -1) : null
      resource         = coalesce(source.arn, "none")
    })
  }

  source_access = {
    for label, source in local.event_sources : label => concat(
      source.login == null || source.login == "IAM" ? [] : [{ type = source.login, uri = source.secret_arn }],
      source.root_ca_secret_arn == null ? [] : [{ type = "SERVER_ROOT_CA_CERTIFICATE", uri = source.root_ca_secret_arn }],
      source.virtual_host == null ? [] : [{ type = "VIRTUAL_HOST", uri = source.virtual_host }],
      [for id in source.subnet_ids : { type = "VPC_SUBNET", uri = "subnet:${id}" }],
      [for id in source.security_group_ids : { type = "VPC_SECURITY_GROUP", uri = "security_group:${id}" }],
    )
  }

  registries = [for source in values(var.event_sources) : source.schema_registry if source.schema_registry != null]

  registry_access = {
    for label, source in var.event_sources : label => source.schema_registry == null ? [] : concat(
      source.schema_registry.login == null ? [] : [{ type = source.schema_registry.login, uri = source.schema_registry.secret_arn }],
      source.schema_registry.root_ca_secret_arn == null ? [] : [{ type = "SERVER_ROOT_CA_CERTIFICATE", uri = source.schema_registry.root_ca_secret_arn }],
    )
  }

  dead_letter = var.durable == null || var.async == null ? null : var.async.on_failure

  function_url_principals = var.function_url == null ? {} : var.function_url.principals

  alarm_catalog = {
    errors                = { on = true, metric = "Errors", statistic = "Sum", threshold = 1, text = "The code failed. Look at the logs." }
    throttles             = { on = true, metric = "Throttles", statistic = "Sum", threshold = 1, text = "Calls were refused. Raise reserved_concurrency or the quota of the account." }
    duration              = { on = true, metric = "Duration", statistic = "Maximum", threshold = floor(var.timeout * 800), text = "A run comes close to the timeout. Raise timeout or memory_size, or make the code faster." }
    async_dropped         = { on = true, metric = "AsyncEventsDropped", statistic = "Sum", threshold = 1, text = "Events were given up after all retries. Look at async.on_failure." }
    delivery_failures     = { on = try(var.async.on_failure != null || var.async.on_success != null, false) || anytrue([for source in values(var.event_sources) : contains(["dynamodb", "kinesis"], source.type) && source.on_failure != null]), metric = var.durable == null ? "DestinationDeliveryFailures" : "DeadLetterErrors", statistic = "Sum", threshold = 1, text = "A result did not reach on_failure or on_success. Check the key and the policy of the target." }
    recursion_stopped     = { on = !var.allow_recursion, metric = "RecursiveInvocationsDropped", statistic = "Sum", threshold = 1, text = "Lambda stopped a loop. The function writes to the source that starts it." }
    iterator_age          = { on = length([for source in values(var.event_sources) : source if contains(["dynamodb", "kinesis", "documentdb"], source.type)]) > 0, metric = "IteratorAge", statistic = "Maximum", threshold = 300000, text = "The function is behind its stream. Look for errors, or raise parallel." }
    concurrency           = { on = coalesce(var.reserved_concurrency, 0) > 0, metric = "ConcurrentExecutions", statistic = "Maximum", threshold = ceil(coalesce(var.reserved_concurrency, 0) * 0.8), text = "Nearly all of reserved_concurrency is in use." }
    provisioned_spillover = { on = var.provisioned_concurrency != null, metric = "ProvisionedConcurrencySpilloverInvocations", statistic = "Sum", threshold = 1, text = "More calls than warm copies. Raise provisioned_concurrency, or provisioned_scaling.max." }
    url_errors            = { on = var.function_url != null, metric = "Url5xxCount", statistic = "Sum", threshold = 1, text = "The address of the function answered with an error. Look at the logs." }
  }

  alarm_keys = ["errors", "throttles", "duration", "async_dropped", "delivery_failures", "recursion_stopped", "iterator_age", "concurrency", "provisioned_spillover", "url_errors"]

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = "${local.name}: ${alarm.text}"
      namespace           = "AWS/Lambda"
      metric_name         = alarm.metric
      dimensions          = { FunctionName = local.name }
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = 1
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      comparison_operator = "GreaterThanOrEqualToThreshold"
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && alarm.on && !contains(var.alarms.disabled, key)
  }

  capacity_provider_arn = local.managed ? (var.capacity_provider.create == null ? var.capacity_provider.arn : aws_lambda_capacity_provider.this[0].arn) : null

  destinations = concat(
    [for source in values(var.event_sources) : source.on_failure if source.on_failure != null],
    try(var.async.on_failure, null)[*],
    try(var.async.on_success, null)[*],
  )

  read_secrets = concat(
    values(var.secrets)[*].arn,
    [for source in values(var.event_sources) : source.secret_arn if source.secret_arn != null],
    [for source in values(var.event_sources) : source.root_ca_secret_arn if source.root_ca_secret_arn != null],
    [for registry in local.registries : registry.secret_arn if registry.secret_arn != null],
    [for registry in local.registries : registry.root_ca_secret_arn if registry.root_ca_secret_arn != null],
  )

  uses_key = var.encryption == "customer_key" && (length(local.read_secrets) + length(local.destinations) + length(var.event_sources) > 0 || var.durable != null)

  read_keys = concat(
    local.uses_key ? [local.kms_key_arn] : [],
    [for secret in values(var.secrets) : secret.kms_key_arn if secret.kms_key_arn != null],
    [for source in values(var.event_sources) : source.kms_key_arn if source.kms_key_arn != null],
    [for source in values(var.event_sources) : source.secret_kms_key_arn if source.secret_kms_key_arn != null],
    [for target in local.destinations : target.kms_key_arn if target.kms_key_arn != null],
    [for system in var.file_system[*] : system.bucket_kms_key_arn if system.bucket_kms_key_arn != null],
  )

  write_keys = length(local.destinations) == 0 ? [] : concat(
    var.encryption == "customer_key" ? [local.kms_key_arn] : [],
    [for target in local.destinations : target.kms_key_arn if target.kms_key_arn != null],
  )

  destination_actions = {
    sqs    = ["sqs:SendMessage"]
    sns    = ["sns:Publish"]
    lambda = ["lambda:InvokeFunction"]
    events = ["events:PutEvents"]
  }

  source_actions = {
    sqs      = ["sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
    dynamodb = ["dynamodb:DescribeStream", "dynamodb:GetRecords", "dynamodb:GetShardIterator"]
    kinesis  = ["kinesis:DescribeStream", "kinesis:DescribeStreamSummary", "kinesis:GetRecords", "kinesis:GetShardIterator", "kinesis:ListShards"]
    msk      = ["kafka:DescribeClusterV2", "kafka:GetBootstrapBrokers"]
    mq       = ["mq:DescribeBroker"]
  }

  network_actions = ["ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSubnets", "ec2:DeleteNetworkInterface", "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses"]
  poller_actions  = ["ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeVpcs", "ec2:DeleteNetworkInterface", "ec2:DescribeSubnets", "ec2:DescribeSecurityGroups"]

  statements = concat(
    [{ Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${module.log_group.arn}:*" }],
    [for type, actions in local.source_actions : {
      Sid      = "Read${title(type)}"
      Effect   = "Allow"
      Action   = actions
      Resource = [for source in values(local.event_sources) : source.resource if source.type == type]
    } if contains(values(var.event_sources)[*].type, type)],
    [for type in ["dynamodb"] : { Sid = "FindStreams", Effect = "Allow", Action = ["dynamodb:ListStreams"], Resource = "*" } if contains(values(var.event_sources)[*].type, type)],
    [for type in ["documentdb"] : { Sid = "FindClusters", Effect = "Allow", Action = ["rds:DescribeDBClusters", "rds:DescribeDBClusterParameters", "rds:DescribeDBSubnetGroups"], Resource = "*" } if contains(values(var.event_sources)[*].type, type)],
    [for label, source in local.event_sources : {
      Sid      = "FindLogin${title(replace(replace(label, "-", ""), "_", ""))}"
      Effect   = "Allow"
      Action   = ["kafka:ListScramSecrets"]
      Resource = source.resource
    } if source.type == "msk" && source.login == "SASL_SCRAM_512_AUTH"],
    flatten([for label, source in local.event_sources : [
      for action, resource in {
        "kafka-cluster:Connect"       = source.resource
        "kafka-cluster:DescribeTopic" = "${replace(source.resource, ":cluster/", ":topic/")}/${coalesce(source.topic, "-")}"
        "kafka-cluster:ReadData"      = "${replace(source.resource, ":cluster/", ":topic/")}/${coalesce(source.topic, "-")}"
        "kafka-cluster:AlterGroup"    = "${replace(source.resource, ":cluster/", ":group/")}/${coalesce(source.consumer_group_id, "*")}"
        "kafka-cluster:DescribeGroup" = "${replace(source.resource, ":cluster/", ":group/")}/${coalesce(source.consumer_group_id, "*")}"
      } : { Effect = "Allow", Action = [action], Resource = resource }
    ] if source.type == "msk" && source.login == "IAM"]),
    [for uris in [distinct([for registry in local.registries : registry.uri if startswith(registry.uri, "arn:")])] : { Sid = "ReadSchemaRegistry", Effect = "Allow", Action = ["glue:GetRegistry"], Resource = uris } if length(uris) > 0],
    [for on in [anytrue([for registry in local.registries : startswith(registry.uri, "arn:")])] : { Sid = "ReadSchemas", Effect = "Allow", Action = ["glue:GetSchemaVersion"], Resource = "*" } if on],
    [for on in [anytrue([for source in values(var.event_sources) : contains(["msk", "mq", "documentdb"], source.type) || length(source.subnet_ids) > 0])] : { Sid = "ReachSources", Effect = "Allow", Action = local.poller_actions, Resource = "*" } if on],
    [for on in [var.network != null] : { Sid = "UseNetwork", Effect = "Allow", Action = local.network_actions, Resource = "*" } if on],
    [for service, actions in local.destination_actions : {
      Sid      = "Send${title(service)}"
      Effect   = "Allow"
      Action   = actions
      Resource = [for target in local.destinations : target.arn if split(":", target.arn)[2] == service]
    } if contains([for target in local.destinations : split(":", target.arn)[2]], service)],
    [for bucket in [[for target in local.destinations : target.arn if split(":", target.arn)[2] == "s3"]] : {
      Sid       = "SendS3"
      Effect    = "Allow"
      Action    = ["s3:PutObject", "s3:ListBucket"]
      Resource  = concat(bucket, [for arn in bucket : "${arn}/*"])
      Condition = { StringEquals = { "s3:ResourceAccount" = local.account_id } }
    } if length(bucket) > 0],
    [for on in [length(local.read_secrets) > 0] : {
      Sid      = "ReadSecrets"
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = [for arn in local.read_secrets : arn if split(":", arn)[2] == "secretsmanager"]
    } if on && contains([for arn in local.read_secrets : split(":", arn)[2]], "secretsmanager")],
    [for on in [length(local.read_secrets) > 0] : {
      Sid      = "ReadParameters"
      Effect   = "Allow"
      Action   = ["ssm:GetParameter", "ssm:GetParameters"]
      Resource = [for arn in local.read_secrets : arn if split(":", arn)[2] == "ssm"]
    } if on && contains([for arn in local.read_secrets : split(":", arn)[2]], "ssm")],
    [for keys in [distinct(local.read_keys)] : { Sid = "UseKeys", Effect = "Allow", Action = ["kms:Decrypt"], Resource = keys } if length(keys) > 0],
    [for keys in [distinct(local.write_keys)] : { Sid = "UseTargetKeys", Effect = "Allow", Action = ["kms:GenerateDataKey"], Resource = keys } if length(keys) > 0],
    [for system in var.file_system[*] : {
      Sid       = "MountFiles"
      Effect    = "Allow"
      Action    = concat(["elasticfilesystem:ClientMount"], system.read_only ? [] : ["elasticfilesystem:ClientWrite"])
      Resource  = "arn:${local.partition}:elasticfilesystem:${local.region}:${local.account_id}:file-system/*"
      Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = system.arn } }
    } if strcontains(system.arn, ":elasticfilesystem:")],
    [for system in var.file_system[*] : {
      Sid       = "MountS3Files"
      Effect    = "Allow"
      Action    = concat(["s3files:ClientMount"], system.read_only ? [] : ["s3files:ClientWrite"])
      Resource  = split("/access-point/", system.arn)[0]
      Condition = { StringEquals = { "s3files:AccessPointArn" = system.arn } }
    } if strcontains(system.arn, ":s3files:")],
    [for system in var.file_system[*] : { Sid = "ReadBucket", Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion"], Resource = "${system.bucket_arn}/*" } if system.bucket_arn != null],
    [for image in var.code.image[*] : {
      Sid      = "PullImage"
      Effect   = "Allow"
      Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      Resource = format("arn:%s:ecr:%s:%s:repository/%s", local.partition, local.region, split(".", image.uri)[0], regex("^[^/]+/([^:@]+)", image.uri)[0])
    }],
    [for on in [var.durable != null] : { Sid = "SaveProgress", Effect = "Allow", Action = ["lambda:CheckpointDurableExecution", "lambda:GetDurableExecutionState"], Resource = "${local.function_arn}:*" } if on],
    [for on in [var.tracing || var.application_signals_layer_arn != null] : { Sid = "WriteTraces", Effect = "Allow", Action = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"], Resource = "*" } if on],
  )

  gradual         = var.release == null ? false : var.release.type != "blue_green"
  release_percent = var.release == null ? null : var.release.type == "canary" ? coalesce(var.release.canary_percent, 10) : coalesce(var.release.step_percent, 20)
  release_wait    = var.release == null ? null : coalesce(var.release.wait_minutes, 10)
  all_at_once     = "CodeDeployDefault.LambdaAllAtOnce"
  codedeploy_arn  = "arn:${local.partition}:codedeploy:${local.region}:${local.account_id}"

  release_alerts = try(values(var.release.alerts), [])
  release_events = {
    started     = "DeploymentStart"
    succeeded   = "DeploymentSuccess"
    failed      = "DeploymentFailure"
    stopped     = "DeploymentStop"
    rolled_back = "DeploymentRollback"
  }

  release_statements = concat(
    [
      { Sid = "MoveAlias", Effect = "Allow", Action = ["lambda:GetAlias", "lambda:UpdateAlias", "lambda:GetProvisionedConcurrencyConfig"], Resource = [local.function_arn, "${local.function_arn}:*"] },
      { Sid = "ReadAlarms", Effect = "Allow", Action = ["cloudwatch:DescribeAlarms"], Resource = "*" },
    ],
    [for arns in [try(values(var.release.hook_arns), [])] : { Sid = "RunTests", Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = flatten([for arn in arns : [arn, "${arn}:*"]]) } if length(arns) > 0],
    [for arns in [distinct(local.release_alerts[*].sns_topic_arn)] : { Sid = "SendAlerts", Effect = "Allow", Action = ["sns:Publish"], Resource = arns } if length(arns) > 0],
    [for arns in [distinct([for alert in local.release_alerts : alert.kms_key_arn if alert.kms_key_arn != null])] : { Sid = "UseAlertKeys", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = arns } if length(arns) > 0],
  )

  artifacts       = try(var.deployer.artifacts, null)
  artifact_prefix = try(coalesce(local.artifacts.prefix, local.name), null)

  deployer_statements = concat(
    [
      {
        Sid      = "ReleaseCode"
        Effect   = "Allow"
        Action   = concat(["lambda:GetFunction", "lambda:GetFunctionConfiguration", "lambda:UpdateFunctionCode", "lambda:PublishVersion", "lambda:ListVersionsByFunction", "lambda:GetAlias", "lambda:InvokeFunction"], var.release == null ? ["lambda:UpdateAlias"] : [])
        Resource = [local.function_arn, "${local.function_arn}:*"]
      },
      {
        Sid      = "DeleteOldVersions"
        Effect   = "Allow"
        Action   = ["lambda:DeleteFunction"]
        Resource = ["${local.function_arn}:*"]
      },
    ],
    [for release in var.release[*] : { Sid = "StartRelease", Effect = "Allow", Action = ["codedeploy:CreateDeployment", "codedeploy:GetDeployment"], Resource = "${local.codedeploy_arn}:deploymentgroup:${local.name}/${local.name}" }],
    [for release in var.release[*] : { Sid = "RegisterRelease", Effect = "Allow", Action = ["codedeploy:RegisterApplicationRevision", "codedeploy:GetApplicationRevision"], Resource = "${local.codedeploy_arn}:application:${local.name}" }],
    [for release in var.release[*] : { Sid = "ReadReleaseType", Effect = "Allow", Action = ["codedeploy:GetDeploymentConfig"], Resource = ["${local.codedeploy_arn}:deploymentconfig:${local.all_at_once}", "${local.codedeploy_arn}:deploymentconfig:${local.name}-*"] }],
    [for store in local.artifacts[*] : { Sid = "FindZips", Effect = "Allow", Action = ["s3:ListBucket"], Resource = store.bucket_arn, Condition = { StringLike = { "s3:prefix" = ["${local.artifact_prefix}/*"] } } }],
    [for store in local.artifacts[*] : { Sid = "FindBucket", Effect = "Allow", Action = ["s3:GetBucketLocation"], Resource = store.bucket_arn }],
    [for store in local.artifacts[*] : { Sid = "StoreZips", Effect = "Allow", Action = ["s3:GetObject", "s3:GetObjectVersion", "s3:PutObject"], Resource = "${store.bucket_arn}/${local.artifact_prefix}/*" }],
    [for repository in try(var.deployer.repository_arn, null)[*] : {
      Sid      = "PushImages"
      Effect   = "Allow"
      Action   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage"]
      Resource = repository.arn
    }],
    [for repository in try(var.deployer.repository_arn, null)[*] : { Sid = "LogInToEcr", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" }],
    [for keys in [concat(var.encryption == "customer_key" ? [local.kms_key_arn] : [], try(local.artifacts.kms_key_arn, null)[*])] : {
      Sid       = "UseKeys"
      Effect    = "Allow"
      Action    = ["kms:Decrypt", "kms:DescribeKey", "kms:GenerateDataKey"]
      Resource  = keys
      Condition = { StringEquals = { "kms:ViaService" = [for service in ["lambda", "s3"] : "${service}.${local.region}.${data.aws_partition.current.dns_suffix}"] } }
    } if length(keys) > 0],
  )
}
