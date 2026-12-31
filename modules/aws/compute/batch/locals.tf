locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  short_name    = length(local.rendered_name) <= 32 ? local.rendered_name : "${substr(local.rendered_name, 0, 23)}-${substr(sha256(local.rendered_name), 0, 8)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  key_arn    = one(data.aws_kms_key.this[*].arn)

  arm_types           = "^(default_arm64|(a1|[a-z]+[0-9]+g[a-z-]*|p6e-gb[0-9a-z-]*)([.].*)?)$"
  server_processors   = { for label, environment in var.compute_environments : label => anytrue([for type in environment.instance_types : can(regex(local.arm_types, type))]) ? "arm64" : "x86_64" if environment.runs_on != "fargate" }
  server_environments = { for label, environment in var.compute_environments : label => environment if environment.runs_on != "fargate" }
  server_kinds        = toset([for environment in values(local.server_environments) : environment.runs_on])
  environment_kinds   = { for label, environment in var.compute_environments : label => environment.runs_on == "fargate" && environment.spot ? "fargate_spot" : environment.runs_on }
  resource_types      = { for label, environment in var.compute_environments : label => environment.runs_on == "fargate" ? (environment.spot ? "FARGATE_SPOT" : "FARGATE") : (environment.spot ? "SPOT" : "EC2") }
  image_types         = { for label, environment in local.server_environments : label => "${environment.runs_on == "eks" ? "EKS" : "ECS"}_AL2023${environment.gpu ? "_NVIDIA" : ""}" }
  environment_subnets = { for label, environment in var.compute_environments : label => [for index in range(length(environment.subnet_ids)) : "${label}:${index}"] }
  subnets             = merge([for label, environment in var.compute_environments : { for index, id in environment.subnet_ids : "${label}:${index}" => id }]...)

  eks_cluster_name   = var.eks_cluster == null ? null : element(split("/", var.eks_cluster.arn), -1)
  manages_eks_access = contains(local.server_kinds, "eks") && try(var.eks_cluster.manage_access, false)
  own_server_role    = contains(local.server_kinds, "ec2") && var.server_role == null

  server_policy_arns = concat(
    ["arn:${local.partition}:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"],
    var.session_manager ? ["arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"] : [],
  )

  server_role_names = {
    for kind in local.server_kinds : kind => kind == "eks" ? element(split("/", var.eks_cluster.node_role_arn), -1) : var.server_role == null ? one(module.server_role[*].name) : element(split("/", var.server_role.arn), -1)
  }

  stuck_reasons = {
    no_capacity        = "CAPACITY:INSUFFICIENT_INSTANCE_CAPACITY"
    too_big            = "MISCONFIGURATION:COMPUTE_ENVIRONMENT_MAX_RESOURCE"
    wrong_requirements = "MISCONFIGURATION:JOB_RESOURCE_REQUIREMENT"
  }

  fargate_sizes = {
    "0.25" = [512, 1024, 2048]
    "0.5"  = range(1024, 4097, 1024)
    "1"    = range(2048, 8193, 1024)
    "2"    = range(4096, 16385, 1024)
    "4"    = range(8192, 30721, 1024)
    "8"    = range(16384, 61441, 4096)
    "16"   = range(32768, 122881, 8192)
    "32"   = [61440, 122880, 249856]
  }

  job_sizes = { for label, job in var.job_definitions : label => { vcpus = coalesce(job.vcpus, job.runs_on == "ec2" ? 1 : 0.25), memory_mib = coalesce(job.memory_mib, 512) } }

  ecs_jobs       = { for label, job in var.job_definitions : label => job if job.runs_on != "eks" }
  shapes         = { for label, job in var.job_definitions : label => job.runs_on == "eks" ? "eks" : job.nodes > 1 ? "nodes" : length(job.sidecars) > 0 ? "ecs" : "container" }
  task_trust     = { "ecs-tasks.amazonaws.com" = { source_accounts = [local.account_id] } }
  log_group_name = "/aws/batch/${local.rendered_name}/jobs"

  execution_role_arn = var.execution_role != null ? var.execution_role.arn : one(module.execution_role[*].arn)
  job_role_arns      = { for label, job in local.ecs_jobs : label => job.role == null ? module.job_role[label].arn : job.role.arn }

  container_specs = {
    for label, job in local.ecs_jobs : label => concat(
      [{ name = "main", essential = true, image = job.image, command = job.command, vcpus = local.job_sizes[label].vcpus, memory_mib = local.job_sizes[label].memory_mib, gpus = job.gpus, user = job.user, read_only = job.readonly_root_filesystem, environment = job.environment, secrets = job.secrets, volumes = job.volumes }],
      [for name, sidecar in job.sidecars : { name = name, essential = sidecar.essential, image = sidecar.image, command = sidecar.command, vcpus = sidecar.vcpus, memory_mib = sidecar.memory_mib, gpus = 0, user = sidecar.user, read_only = sidecar.readonly_root_filesystem, environment = sidecar.environment, secrets = sidecar.secrets, volumes = {} }],
    )
  }

  containers = {
    for label, specs in local.container_specs : label => [
      for spec in specs : {
        for key, value in {
          image                  = spec.image
          command                = length(spec.command) > 0 ? spec.command : null
          user                   = spec.user
          readonlyRootFilesystem = spec.read_only
          environment            = [for name, value in spec.environment : { name = name, value = value }]
          secrets                = [for name, arn in spec.secrets : { name = name, valueFrom = arn }]
          mountPoints            = [for name, volume in spec.volumes : { sourceVolume = name, containerPath = volume.path, readOnly = volume.read_only }]
          resourceRequirements = concat(
            [{ type = "VCPU", value = tostring(spec.vcpus) }, { type = "MEMORY", value = tostring(spec.memory_mib) }],
            spec.gpus > 0 ? [{ type = "GPU", value = tostring(spec.gpus) }] : [],
          )
          logConfiguration = {
            logDriver = "awslogs"
            options = {
              awslogs-group         = local.log_group_name
              awslogs-region        = local.region
              awslogs-stream-prefix = spec.name == "main" ? label : "${label}-${spec.name}"
            }
          }
        } : key => value if value != null
      }
    ]
  }

  named_containers = {
    for label, containers in local.containers : label => [
      for index, container in containers : merge(container, { name = local.container_specs[label][index].name, essential = local.container_specs[label][index].essential })
    ]
  }

  tasks = {
    for label, job in local.ecs_jobs : label => {
      for key, value in {
        executionRoleArn     = local.execution_role_arn
        ephemeralStorage     = job.ephemeral_storage_gib == null ? null : { sizeInGiB = job.ephemeral_storage_gib }
        networkConfiguration = job.runs_on == "fargate" ? { assignPublicIp = job.public_ip ? "ENABLED" : "DISABLED" } : null
        runtimePlatform      = job.runs_on == "fargate" ? { cpuArchitecture = upper(coalesce(job.architecture, "arm64")), operatingSystemFamily = "LINUX" } : null
        enableExecuteCommand = job.execute_command ? true : null
        volumes = [
          for name, volume in job.volumes : {
            for field, setting in {
              name = name
              host = volume.efs == null ? {} : null
              efsVolumeConfiguration = volume.efs == null ? null : {
                fileSystemId        = element(split("/", volume.efs.file_system_arn), -1)
                transitEncryption   = "ENABLED"
                authorizationConfig = { accessPointId = element(split("/", volume.efs.access_point_arn), -1), iam = "ENABLED" }
              }
            } : field => setting if setting != null
          }
        ]
      } : key => value if value != null
    }
  }

  images = distinct(flatten([for specs in values(local.container_specs) : [for spec in specs : spec.image]]))
  image_repositories = distinct([
    for image in local.images : try(format("arn:%s:ecr:%s:%s:repository/%s", local.partition, regex(local.repository_pattern, image)[1], regex(local.repository_pattern, image)[0], regex(local.repository_pattern, image)[2]), "")
  ])
  repository_pattern = "^([0-9]{12})[.]dkr[.-]ecr[.]([a-z0-9-]+)[.][^/]+/([^:@]+)"
  repository_arns    = [for arn in local.image_repositories : arn if arn != ""]

  secret_values  = distinct(flatten([for specs in values(local.container_specs) : [for spec in specs : values(spec.secrets)]]))
  secret_arns    = distinct([for arn in local.secret_values : join(":", slice(split(":", arn), 0, 7)) if can(regex(":secretsmanager:", arn))])
  parameter_arns = [for arn in local.secret_values : arn if can(regex(":ssm:", arn))]
  secret_keys    = length(local.secret_values) == 0 ? [] : distinct(concat(var.kms_key_arn[*], var.secrets_kms_key_arns))

  execution_statements = concat(
    [{ Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:*"] }],
    [for arns in [local.repository_arns] : { Sid = "SignInToImages", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = ["*"] } if length(arns) > 0],
    [for arns in [local.repository_arns] : { Sid = "PullImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], Resource = arns } if length(arns) > 0],
    [for arns in [local.secret_arns] : { Sid = "ReadSecrets", Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = arns } if length(arns) > 0],
    [for arns in [local.parameter_arns] : { Sid = "ReadParameters", Effect = "Allow", Action = ["ssm:GetParameters"], Resource = arns } if length(arns) > 0],
    [for arns in [local.secret_keys] : { Sid = "DecryptSecrets", Effect = "Allow", Action = ["kms:Decrypt"], Resource = arns, Condition = { StringLike = { "kms:ViaService" = ["secretsmanager.*.amazonaws.com", "ssm.*.amazonaws.com"] } } } if length(arns) > 0],
  )

  job_statements = {
    for label, job in local.ecs_jobs : label => concat(
      [
        for name, volume in job.volumes : {
          Sid       = "UseFiles${replace(title(replace(name, "-", " ")), " ", "")}"
          Effect    = "Allow"
          Action    = concat(["elasticfilesystem:ClientMount"], volume.read_only ? [] : ["elasticfilesystem:ClientWrite"])
          Resource  = [volume.efs.file_system_arn]
          Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = [volume.efs.access_point_arn] } }
        } if volume.efs != null
      ],
      [for on in [job.execute_command] : { Sid = "OpenShell", Effect = "Allow", Action = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"], Resource = ["*"] } if on],
    )
  }

  schedule_group = "${local.short_name}-batch"

  schedule_inputs = {
    for label, schedule in var.schedules : label => {
      JobName         = "${local.short_name}-${label}"
      JobQueue        = aws_batch_job_queue.this[schedule.job_queue].arn
      JobDefinition   = aws_batch_job_definition.this[schedule.job_definition].arn
      Parameters      = length(schedule.parameters) > 0 ? schedule.parameters : null
      ShareIdentifier = schedule.share_identifier
      ArrayProperties = schedule.array_size == null ? null : { Size = schedule.array_size }
      ContainerOverrides = length(schedule.command) + length(schedule.environment) == 0 ? null : {
        for key, value in {
          Command     = length(schedule.command) > 0 ? schedule.command : null
          Environment = [for name, value in schedule.environment : { Name = name, Value = value }]
        } : key => value if value != null
      }
    }
  }

  event_paths = {
    for label, event in var.events : label => merge(
      { for index, name in keys(event.environment_from_event) : "e${index}" => event.environment_from_event[name] },
      { for index, name in keys(event.parameters_from_event) : "p${index}" => event.parameters_from_event[name] },
    )
  }

  event_templates = {
    for label, event in var.events : label => replace(replace(jsonencode(merge(
      length(event.environment_from_event) == 0 ? {} : { ContainerOverrides = { Environment = [for index, name in keys(event.environment_from_event) : { Name = name, Value = "<e${index}>" }] } },
      length(event.parameters_from_event) == 0 ? {} : { Parameters = { for index, name in keys(event.parameters_from_event) : name => "<p${index}>" } },
    )), "\\u003c", "<"), "\\u003e", ">")
  }

  started            = concat(values(var.schedules)[*].job_queue, values(var.events)[*].job_queue)
  started_jobs       = concat(values(var.schedules)[*].job_definition, values(var.events)[*].job_definition)
  dead_letter_keys   = var.dead_letter_queue == null ? [] : var.dead_letter_queue.kms_key_arn[*]
  schedule_key_scope = "arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule/${local.schedule_group}/*"

  start_trust = merge(
    length(var.schedules) == 0 ? {} : {
      "scheduler.amazonaws.com" = {
        source_accounts = [local.account_id]
        source_arns     = ["arn:${local.partition}:scheduler:${local.region}:${local.account_id}:schedule-group/${local.schedule_group}"]
      }
    },
    length(var.events) == 0 ? {} : {
      "events.amazonaws.com" = {
        source_accounts = [local.account_id]
        source_arns     = ["arn:${local.partition}:events:${local.region}:${local.account_id}:rule/*${local.short_name}-batch-start-*"]
      }
    },
  )

  start_statements = concat(
    [{
      Sid    = "StartJobs"
      Effect = "Allow"
      Action = ["batch:SubmitJob"]
      Resource = concat(
        [for label in distinct(local.started) : aws_batch_job_queue.this[label].arn],
        [for label in distinct(local.started_jobs) : "${aws_batch_job_definition.this[label].arn_prefix}:*"],
      )
    }],
    [for on in [length(var.schedules) > 0 && var.encryption == "customer_key"] : { Sid = "ReadSchedules", Effect = "Allow", Action = ["kms:Decrypt"], Resource = [var.kms_key_arn], Condition = { ArnLike = { "kms:EncryptionContext:aws:scheduler:schedule:arn" = [local.schedule_key_scope] } } } if on],
    [for on in [length(var.schedules) > 0 && var.dead_letter_queue != null] : { Sid = "KeepFailedStarts", Effect = "Allow", Action = ["sqs:SendMessage"], Resource = [var.dead_letter_queue.arn] } if on],
    [for on in [length(var.schedules) > 0 && length(local.dead_letter_keys) > 0] : { Sid = "EncryptFailedStarts", Effect = "Allow", Action = ["kms:Decrypt", "kms:GenerateDataKey"], Resource = local.dead_letter_keys, Condition = { StringEquals = { "kms:ViaService" = ["sqs.${local.region}.amazonaws.com"] } } } if on],
  )

  submit_statements = [
    {
      Sid    = "StartJobs"
      Effect = "Allow"
      Action = ["batch:SubmitJob"]
      Resource = concat(
        [for queue in values(aws_batch_job_queue.this) : queue.arn],
        flatten([for definition in values(aws_batch_job_definition.this) : [definition.arn_prefix, "${definition.arn_prefix}:*"]]),
      )
    },
    { Sid = "ReadJobs", Effect = "Allow", Action = ["batch:DescribeJobs"], Resource = ["*"] },
  ]

  alert_statuses = { failed = "FAILED", running = "RUNNING", succeeded = "SUCCEEDED" }
  alert_queues   = { for label, alert in var.alerts : label => [for queue in sort(alert.job_queues == null ? keys(var.job_queues) : alert.job_queues) : aws_batch_job_queue.this[queue].arn] }

  alert_patterns = merge(
    {
      for label, alert in var.alerts : "${label}-jobs" => {
        label   = label
        blocked = false
        pattern = { source = ["aws.batch"], detail-type = ["Batch Job State Change"], detail = { jobQueue = local.alert_queues[label], status = [for event in sort(alert.events) : local.alert_statuses[event] if event != "queue_blocked"] } }
      } if length(setsubtract(alert.events, ["queue_blocked"])) > 0
    },
    {
      for label, alert in var.alerts : "${label}-queue" => {
        label   = label
        blocked = true
        pattern = { source = ["aws.batch"], detail-type = ["Batch Job Queue Blocked"], detail = { jobQueue = local.alert_queues[label] } }
      } if contains(alert.events, "queue_blocked")
    },
  )

  queue_alarms = {
    failed_jobs = { metric = "JobsMovedToFailed", statistic = "Sum", threshold = 1, text = "Jobs failed in the queue %s. Look at the status reason of the job in Batch, and at its log." }
    slow_start  = { metric = "JobAttemptRunnableToStartingDuration", statistic = "Maximum", threshold = 900000, text = "A job in the queue %s waited long before it started. Raise max_vcpus, add another environment, or look for a job that blocks the queue." }
    long_jobs   = { metric = "JobAttemptExecutionDuration", statistic = "Maximum", threshold = null, text = "A job in the queue %s ran longer than usual. Look at its log, and at the size of its input." }
  }

  alarm_catalog = merge(
    merge([
      for queue in keys(var.job_queues) : {
        for key, alarm in local.queue_alarms : "${queue}_${key}" => {
          namespace  = "AWS/Batch"
          metric     = alarm.metric
          statistic  = alarm.statistic
          threshold  = alarm.threshold
          dimensions = { JobQueueName = "${local.rendered_name}-${queue}" }
          text       = format(alarm.text, "${local.rendered_name}-${queue}")
        }
      }
    ]...),
    length(var.schedules) == 0 ? {} : {
      schedules_failed = {
        namespace  = "AWS/Scheduler"
        metric     = "TargetErrorCount"
        statistic  = "Sum"
        threshold  = 1
        dimensions = { ScheduleGroup = local.schedule_group }
        text       = "A schedule of ${local.rendered_name} could not start its job. Look at the rights of the role and at the dead-letter queue."
      }
    },
    {
      for label, event in var.events : "${label}_not_started" => {
        namespace  = "AWS/Events"
        metric     = "FailedInvocations"
        statistic  = "Sum"
        threshold  = 1
        dimensions = merge({ RuleName = "${local.short_name}-batch-start-${label}" }, event.bus_name == "default" ? {} : { EventBusName = event.bus_name })
        text       = "An event could not start the job ${local.rendered_name}-${event.job_definition}. Look at the rights of the role and at the dead-letter queue."
      }
    },
  )

  alarm_keys = keys(local.alarm_catalog)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = alarm.namespace
      metric_name         = alarm.metric
      dimensions          = alarm.dimensions
      statistic           = alarm.statistic
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}
