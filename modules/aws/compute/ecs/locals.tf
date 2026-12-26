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
  dns_suffix = data.aws_partition.current.dns_suffix
  region     = data.aws_region.current.region
  key_arn    = one(data.aws_kms_key.this[*].arn)
  task_trust = { "ecs-tasks.amazonaws.com" = { source_accounts = [local.account_id], source_arns = ["arn:${local.partition}:ecs:${local.region}:${local.account_id}:*"] } }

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

  container_states   = { started = "START", completed = "COMPLETE", succeeded = "SUCCESS", healthy = "HEALTHY" }
  release_strategies = { rolling = "ROLLING", blue_green = "BLUE_GREEN", canary = "CANARY", linear = "LINEAR" }
  compatibilities    = { fargate = "FARGATE", managed_servers = "MANAGED_INSTANCES", own_servers = "EC2" }

  hook_stages = {
    reconcile           = "RECONCILE_SERVICE"
    before_start        = "PRE_SCALE_UP"
    after_start         = "POST_SCALE_UP"
    during_test_traffic = "TEST_TRAFFIC_SHIFT"
    after_test_traffic  = "POST_TEST_TRAFFIC_SHIFT"
    before_traffic      = "PRE_PRODUCTION_TRAFFIC_SHIFT"
    during_traffic      = "PRODUCTION_TRAFFIC_SHIFT"
    after_traffic       = "POST_PRODUCTION_TRAFFIC_SHIFT"
  }

  capacity_kinds   = { for name, provider in local.capacity_providers : name => provider.runs_on }
  default_capacity = var.existing_cluster == null ? var.cluster.default_capacity : { fargate = { weight = 1, base = 0 } }

  service_containers = {
    for label, item in var.services : label => merge(
      {
        app = {
          image                 = item.image
          essential             = true
          command               = item.command
          entry_point           = item.entry_point
          working_directory     = item.working_directory
          user                  = item.user
          environment_variables = item.environment_variables
          secrets               = item.secrets
          read_only             = item.read_only
          vcpus                 = null
          memory_mib            = null
          gpus                  = item.gpus
          stop_timeout_seconds  = item.stop_timeout_seconds
          depends_on            = item.depends_on
          health_check          = item.health_check
          mounts                = item.mounts
          limits                = item.limits
          ports                 = merge(item.port == null ? {} : { (tostring(coalesce(item.port, 0))) = { protocol = "tcp", app_protocol = null } }, item.ports)
        }
      },
      item.sidecars,
    )
  }

  service_capacity = { for label, item in var.services : label => item.run_on_every_server ? {} : item.capacity == null ? local.default_capacity : item.capacity }

  elastic = {
    for label, item in var.services : label => coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min])
  }

  release_steps = { for label, item in var.services : label => { rolling = 0, blue_green = 1, canary = 2, linear = ceil(100 / coalesce(item.release.step_percent, 20)) }[item.release.type] }

  service = {
    for label, item in var.services : label => {
      name               = "${local.rendered_name}-${label}"
      arn                = "arn:${local.partition}:ecs:${local.region}:${local.account_id}:service/${local.cluster.name}/${local.rendered_name}-${label}"
      tags               = merge(var.tags, item.tags, local.governance_tags, { Name = "${local.rendered_name}-${label}" })
      containers         = local.service_containers[label]
      ports              = merge(values(local.service_containers[label])[*].ports...)
      port_numbers       = flatten([for container in values(local.service_containers[label]) : keys(container.ports)])
      port_owners        = merge([for name, container in local.service_containers[label] : { for number in keys(container.ports) : number => name }]...)
      port_names         = merge([for container in values(local.service_containers[label]) : { for number, port in container.ports : number => "port-${number}-${port.protocol}" }]...)
      capacity           = local.service_capacity[label]
      runs_on            = item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys(local.service_capacity[label])[0], "fargate"), "fargate")
      subnet_ids         = item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids
      security_group_ids = item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids
      one_zone           = coalesce(item.network.one_zone, item.network.subnet_ids == null ? try(var.network.one_zone, false) : false)
      type               = item.release.type
      min                = item.copies.min
      max                = coalesce(item.copies.max, item.copies.min)
      elastic            = local.elastic[label]
      can_be_zero        = item.copies.min == 0 || anytrue([for schedule in values(item.scaling.schedules) : schedule.min == 0])
      cpu_target         = !local.elastic[label] ? 0 : item.scaling.cpu != null ? item.scaling.cpu : item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null ? 0 : 60
      log_group_name     = "/aws/ecs/${local.rendered_name}/${label}"
      ebs                = [for name, volume in item.volumes : merge(volume.ebs, { name = name }) if volume.ebs != null]
      functions          = [for hook in values(item.release.hooks) : hook.lambda_arn if hook.pause == null]
      needs_infrastructure = anytrue(concat(
        [for volume in values(item.volumes) : volume.ebs != null],
        [for balancer in values(item.load_balancers) : balancer.release != null],
        [length(item.vpc_lattice) > 0],
        [for hook in values(item.release.hooks) : hook.pause == null],
      ))
      release_minutes = 30 + coalesce(item.release.keep_old_minutes, 10) + local.release_steps[label] * coalesce(item.release.wait_minutes, contains(["canary", "linear"], item.release.type) ? 10 : 0) + (item.release.type == "rolling" ? 0 : 30) + (anytrue([for balancer in values(item.load_balancers) : try(strcontains(balancer.release.listener_rule_arn, ":listener/net/"), false)]) ? 10 * (local.release_steps[label] + 1) : 0) + sum(concat([0], [for hook in values(item.release.hooks) : (hook.pause == null ? 60 : hook.pause.timeout_minutes) * sum([for stage in hook.stages : contains(["before_traffic", "during_traffic"], stage) ? local.release_steps[label] : 1])]))
    }
  }

  subnet_groups = merge(var.network == null ? {} : { "/shared" = var.network.subnet_ids }, { for label, item in var.services : label => item.network.subnet_ids if item.network.subnet_ids != null })
  service_zones = { for label, item in var.services : label => [for index in range(length(local.service[label].subnet_ids)) : data.aws_subnet.service["${item.network.subnet_ids == null ? "/shared" : label}:${index}"].availability_zone] }
  zones_without_arm = {
    for label, item in var.services : label => distinct([
      for index in range(length(local.service[label].subnet_ids)) : data.aws_subnet.service["${item.network.subnet_ids == null ? "/shared" : label}:${index}"].availability_zone
      if item.architecture == "arm64" && local.service[label].runs_on == "fargate" && data.aws_subnet.service["${item.network.subnet_ids == null ? "/shared" : label}:${index}"].availability_zone_id == "use1-az3"
    ])
  }
  shared_subnets = merge([for group, ids in local.subnet_groups : { for index, id in ids : "${group}:${index}" => id }]...)

  container_definitions = {
    for label, service in local.service : label => [
      for name, container in service.containers : {
        for key, value in {
          name                   = name
          image                  = container.image
          essential              = container.essential
          command                = length(container.command) > 0 ? container.command : null
          entryPoint             = length(container.entry_point) > 0 ? container.entry_point : null
          workingDirectory       = container.working_directory
          user                   = container.user
          readonlyRootFilesystem = container.read_only
          cpu                    = container.vcpus == null ? null : floor(container.vcpus * 1024)
          memory                 = container.memory_mib
          stopTimeout            = container.stop_timeout_seconds
          environment            = [for variable, content in container.environment_variables : { name = variable, value = content }]
          secrets                = [for variable, arn in container.secrets : { name = variable, valueFrom = arn }]
          mountPoints            = [for volume, mount in container.mounts : { sourceVolume = volume, containerPath = mount.path, readOnly = mount.read_only }]
          dependsOn              = [for other, state in container.depends_on : { containerName = other, condition = lookup(local.container_states, state, state) }]
          ulimits                = [for limit, size in container.limits : { name = limit, softLimit = size.soft, hardLimit = size.hard }]
          resourceRequirements   = container.gpus > 0 ? [{ type = "GPU", value = tostring(container.gpus) }] : null
          linuxParameters        = var.services[label].shell_access ? { initProcessEnabled = true } : null
          portMappings = [
            for number, port in container.ports : {
              for field, setting in { name = service.port_names[number], containerPort = try(tonumber(number), 0), protocol = port.protocol, appProtocol = port.app_protocol } : field => setting if setting != null
            }
          ]
          healthCheck = container.health_check == null ? null : {
            command     = contains(["CMD", "CMD-SHELL"], try(container.health_check.command[0], "")) ? container.health_check.command : concat(["CMD"], container.health_check.command)
            interval    = container.health_check.interval_seconds
            timeout     = container.health_check.timeout_seconds
            retries     = container.health_check.retries
            startPeriod = container.health_check.start_period_seconds
          }
          logConfiguration = !var.services[label].logs.create ? null : {
            logDriver = "awslogs"
            options   = { awslogs-group = service.log_group_name, awslogs-region = terraform_data.region.output, awslogs-stream-prefix = name }
          }
        } : key => value if value != null
      }
    ]
  }

  repository_pattern = "^([0-9]{12})[.]dkr[.-]ecr(?:-fips)?[.]([a-z0-9-]+)[.][^/]+/([^:@]+)"

  service_needs = {
    for label, service in local.service : label => {
      repositories = distinct(concat([for container in values(service.containers) : format("arn:%s:ecr:%s:%s:repository/%s", local.partition, regex(local.repository_pattern, container.image)[1], regex(local.repository_pattern, container.image)[0], regex(local.repository_pattern, container.image)[2]) if can(regex(local.repository_pattern, container.image))], try(values(var.services[label].deployer.repository_arns), [])))
      secrets      = distinct(flatten([for container in values(service.containers) : [for arn in values(container.secrets) : join(":", slice(split(":", arn), 0, 7)) if can(regex("^arn:aws[a-z-]*:secretsmanager:[^:]*:[^:]*:secret:", arn))]]))
      parameters   = distinct(flatten([for container in values(service.containers) : [for arn in values(container.secrets) : arn if can(regex("^arn:aws[a-z-]*:ssm:", arn))]]))
      keys         = sum(concat([0], [for container in values(service.containers) : length(container.secrets)])) == 0 ? [] : distinct(concat(var.kms_key_arn[*], var.services[label].secrets_kms_key_arns))
    }
  }

  execution_statements = {
    for label, needs in local.service_needs : label => concat(
      [for on in [var.services[label].logs.create] : { Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.service[label].log_group_name}:*"] } if on],
      [{ Sid = "SignInToImages", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = ["*"] }],
      [for arns in [needs.repositories] : { Sid = "PullImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.secrets] : { Sid = "ReadSecrets", Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.parameters] : { Sid = "ReadParameters", Effect = "Allow", Action = ["ssm:GetParameters"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.keys] : { Sid = "DecryptSecrets", Effect = "Allow", Action = ["kms:Decrypt"], Resource = arns, Condition = { StringLike = { "kms:ViaService" = ["secretsmanager.*.${local.dns_suffix}", "ssm.*.${local.dns_suffix}"] } } } if length(arns) > 0],
    )
  }

  task_statements = {
    for label, item in var.services : label => concat(
      [
        for name, volume in item.volumes : {
          Sid       = "UseFiles${replace(title(replace(replace(name, "-", " "), "_", " ")), " ", "")}"
          Effect    = "Allow"
          Action    = concat(["elasticfilesystem:ClientMount"], anytrue([for container in values(local.service_containers[label]) : try(!container.mounts[name].read_only, false)]) ? ["elasticfilesystem:ClientWrite"] : [])
          Resource  = [volume.efs.file_system_arn]
          Condition = { StringEquals = { "elasticfilesystem:AccessPointArn" = [volume.efs.access_point_arn] } }
        } if volume.efs != null
      ],
      [
        for name, volume in item.volumes : {
          Sid       = "UseFiles${replace(title(replace(replace(name, "-", " "), "_", " ")), " ", "")}"
          Effect    = "Allow"
          Action    = concat(["s3files:ClientMount"], anytrue([for container in values(local.service_containers[label]) : try(!container.mounts[name].read_only, false)]) ? ["s3files:ClientWrite"] : [])
          Resource  = [volume.s3_files.file_system_arn]
          Condition = { StringEquals = { "s3files:AccessPointArn" = [volume.s3_files.access_point_arn] } }
        } if volume.s3_files != null
      ],
      [for on in [item.shell_access] : { Sid = "OpenShell", Effect = "Allow", Action = ["ssmmessages:CreateControlChannel", "ssmmessages:CreateDataChannel", "ssmmessages:OpenControlChannel", "ssmmessages:OpenDataChannel"], Resource = ["*"] } if on],
      [for logs in local.shell_logs[*] : { Sid = "FindShellLogs", Effect = "Allow", Action = ["logs:DescribeLogGroups"], Resource = ["*"] } if item.shell_access],
      [for logs in local.shell_logs[*] : { Sid = "WriteShellLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"], Resource = ["${logs.log_group_arn}:*"] } if item.shell_access],
      [for logs in local.shell_logs[*] : { Sid = "DecryptShell", Effect = "Allow", Action = ["kms:Decrypt"], Resource = [logs.kms_key_arn] } if item.shell_access && logs.kms_key_arn != null],
    )
  }

  listener_rule_arns = {
    for label, item in var.services : label => [for balancer in values(item.load_balancers) : compact([balancer.release.listener_rule_arn, balancer.release.test_listener_rule_arn]) if balancer.release != null]
  }

  infrastructure_statements = {
    for label, item in var.services : label => concat(
      [for balancers in [[for balancer in values(item.load_balancers) : balancer if balancer.release != null]] : {
        Sid      = "ReadLoadBalancers"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:DescribeListeners", "elasticloadbalancing:DescribeRules", "elasticloadbalancing:DescribeTargetGroups", "elasticloadbalancing:DescribeTargetHealth"]
        Resource = ["*"]
      } if length(balancers) > 0],
      [for balancers in [[for balancer in values(item.load_balancers) : balancer if balancer.release != null]] : {
        Sid      = "MoveCopies"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:RegisterTargets", "elasticloadbalancing:DeregisterTargets"]
        Resource = flatten([for balancer in balancers : [balancer.target_group_arn, balancer.release.other_target_group_arn]])
      } if length(balancers) > 0],
      [for balancers in [[for balancer in values(item.load_balancers) : balancer if balancer.release != null]] : {
        Sid      = "MoveRequests"
        Effect   = "Allow"
        Action   = ["elasticloadbalancing:ModifyListener", "elasticloadbalancing:ModifyRule"]
        Resource = distinct(flatten([for arns in local.listener_rule_arns[label] : [for arn in arns : [arn, replace(replace(arn, "/(:listener-rule/app/[^/]+/[^/]+/[^/]+)/.*$/", "$1"), ":listener-rule/", ":listener/")]]]))
      } if length(balancers) > 0],
      [for arns in [values(item.vpc_lattice)[*].target_group_arn] : { Sid = "UseLattice", Effect = "Allow", Action = ["vpc-lattice:RegisterTargets", "vpc-lattice:DeregisterTargets", "vpc-lattice:GetTargetGroup", "vpc-lattice:ListTargets"], Resource = arns } if length(arns) > 0],
      [for arns in [values(item.vpc_lattice)[*].target_group_arn] : { Sid = "ReadNetwork", Effect = "Allow", Action = ["ec2:DescribeSubnets", "ec2:DescribeVpcs", "ec2:DescribeInstances"], Resource = ["*"] } if length(arns) > 0],
      [for arns in [local.service[label].functions] : { Sid = "CallHooks", Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = flatten([for arn in arns : [arn, "${arn}:*"]]) } if length(arns) > 0],
      [for volume in local.service[label].ebs : { Sid = "FindKey", Effect = "Allow", Action = ["kms:DescribeKey"], Resource = [var.kms_key_arn] } if var.encryption == "customer_key"],
      [for volume in local.service[label].ebs : {
        Sid       = "EncryptVolumes"
        Effect    = "Allow"
        Action    = concat(["kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext"], volume.snapshot_id == null ? [] : ["kms:ReEncryptFrom", "kms:ReEncryptTo"])
        Resource  = [var.kms_key_arn]
        Condition = { StringEquals = { "kms:ViaService" = "ec2.${local.region}.${local.dns_suffix}" }, "ForAnyValue:StringEquals" = { "kms:EncryptionContextKeys" = "aws:ebs:id" } }
      } if var.encryption == "customer_key"],
      [for volume in local.service[label].ebs : {
        Sid       = "LendKeyToVolumes"
        Effect    = "Allow"
        Action    = ["kms:CreateGrant"]
        Resource  = [var.kms_key_arn]
        Condition = { StringEquals = { "kms:ViaService" = "ec2.${local.region}.${local.dns_suffix}" }, "ForAnyValue:StringEquals" = { "kms:EncryptionContextKeys" = "aws:ebs:id" }, Bool = { "kms:GrantIsForAWSResource" = "true" } }
      } if var.encryption == "customer_key"],
    )
  }

  deployer_statements = {
    for label, item in var.services : label => concat(
      [
        { Sid = "ReadVersions", Effect = "Allow", Action = ["ecs:DescribeTaskDefinition"], Resource = ["*"] },
        { Sid = "MakeVersions", Effect = "Allow", Action = ["ecs:RegisterTaskDefinition", "ecs:TagResource"], Resource = ["arn:${local.partition}:ecs:${local.region}:${local.account_id}:task-definition/${local.service[label].name}:*"] },
        { Sid = "Release", Effect = "Allow", Action = ["ecs:DescribeServices", "ecs:ListServiceDeployments", "ecs:UpdateService"], Resource = [local.service[label].arn] },
        {
          Sid    = "WatchReleases"
          Effect = "Allow"
          Action = ["ecs:ContinueServiceDeployment", "ecs:DescribeServiceDeployments", "ecs:DescribeServiceRevisions", "ecs:StopServiceDeployment"]
          Resource = [
            local.service[label].arn,
            "${replace(local.service[label].arn, ":service/", ":service-deployment/")}/*",
            "${replace(local.service[label].arn, ":service/", ":service-revision/")}/*",
          ]
        },
        { Sid = "UseRoles", Effect = "Allow", Action = ["iam:PassRole"], Resource = [local.role_arns[label], local.execution_role_arns[label]], Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } } },
      ],
      [for arns in [values(item.deployer.repository_arns)] : { Sid = "LogInToEcr", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = ["*"] } if length(arns) > 0],
      [for arns in [values(item.deployer.repository_arns)] : { Sid = "PushImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:CompleteLayerUpload", "ecr:GetDownloadUrlForLayer", "ecr:InitiateLayerUpload", "ecr:PutImage", "ecr:UploadLayerPart"], Resource = arns } if length(arns) > 0],
    ) if item.deployer != null
  }

  role_arns                        = { for label, item in var.services : label => item.role == null ? module.role[label].arn : item.role.arn }
  execution_role_arns              = { for label, item in var.services : label => item.execution_role == null ? module.execution_role[label].arn : item.execution_role.arn }
  service_infrastructure_role_arns = { for label, item in var.services : label => item.infrastructure_role == null ? module.service_infrastructure_role[label].arn : item.infrastructure_role.arn if local.service[label].needs_infrastructure }
  services                         = merge(aws_ecs_service.terraform, aws_ecs_service.pipeline)
  scaling_targets                  = merge(aws_appautoscaling_target.fixed_limits, aws_appautoscaling_target.scheduled)

  scaling_versions = {
    for label, item in var.services : label => {
      managed_by = item.release.managed_by
      limits     = length(item.scaling.schedules) > 0 ? "${local.service[label].min} to ${local.service[label].max}" : "in place"
    } if !item.run_on_every_server
  }

  service_schedules = merge([for label, item in var.services : { for name, schedule in item.scaling.schedules : "${label}/${name}" => merge(schedule, { service = label, name = name }) }]...)

  release_events = {
    release_failed  = { "detail-type" = ["ECS Deployment State Change"], detail = { eventName = ["SERVICE_DEPLOYMENT_FAILED"] } }
    release_started = { "detail-type" = ["ECS Deployment State Change"], detail = { eventName = ["SERVICE_DEPLOYMENT_IN_PROGRESS"] } }
    release_done    = { "detail-type" = ["ECS Deployment State Change"], detail = { eventName = ["SERVICE_DEPLOYMENT_COMPLETED"] } }
    start_failed    = { "detail-type" = ["ECS Service Action"], detail = { eventName = ["SERVICE_TASK_START_IMPAIRED", "SERVICE_TASK_PLACEMENT_FAILURE", "SERVICE_TASK_CONFIGURATION_FAILURE"] } }
  }

  hook_events = { release_waiting = ["HOOK_AWAITING_ACTION"], hook_failed = ["HOOK_FAILED", "HOOK_TIMED_OUT"] }
  copy_events = { copy_crashed = ["EssentialContainerExited", "TaskFailedToStart"], spot_stopped = ["SpotInterruption"] }

  service_alert_events = concat(keys(local.release_events), keys(local.hook_events), keys(local.copy_events))

  alert_choices = {
    for label, alert in var.alerts : label => concat(length(var.services) > 0 ? local.service_alert_events : [], alert.services == null ? keys(local.cluster_alert_patterns) : [])
  }

  alert_events = {
    for label, alert in var.alerts : label => sort(alert.events == null ? setintersection(concat(["release_failed", "start_failed"], keys(local.cluster_alert_patterns)), local.alert_choices[label]) : alert.events)
  }

  alert_services = {
    for label, alert in var.alerts : label => {
      arns = concat(
        [for all in [alert.services == null] : { prefix = "arn:${local.partition}:ecs:${local.region}:${local.account_id}:service/${local.cluster.name}/${local.rendered_name}-" } if all],
        [for name in sort(coalesce(alert.services, [])) : try(local.service[name].arn, name)],
      )
      groups = concat(
        [for all in [alert.services == null] : { prefix = "service:${local.rendered_name}-" } if all],
        [for name in sort(coalesce(alert.services, [])) : "service:${try(local.service[name].name, name)}"],
      )
    }
  }

  alert_patterns = {
    for label, events in local.alert_events : label => one([
      for patterns in [[
        for event in events : merge(concat(
          [for name, pattern in local.release_events : merge(pattern, { resources = local.alert_services[label].arns }) if name == event],
          [for name, names in local.hook_events : { "detail-type" = ["ECS Hook State Change"], detail = { eventName = names, serviceArn = local.alert_services[label].arns } } if name == event],
          [for name, codes in local.copy_events : { "detail-type" = ["ECS Task State Change"], detail = { clusterArn = ["arn:${local.partition}:ecs:${local.region}:${local.account_id}:cluster/${local.cluster.name}"], group = local.alert_services[label].groups, lastStatus = ["STOPPED"], stopCode = codes } } if name == event],
          [for name, pattern in local.cluster_alert_patterns : merge(pattern, { detail = merge(pattern.detail, { clusterArn = ["arn:${local.partition}:ecs:${local.region}:${local.account_id}:cluster/${local.cluster.name}"] }) }) if name == event],
        )...)
        ]] : jsonencode(merge(concat(
          [{ source = ["aws.ecs"] }],
          [for pattern in patterns : pattern if length(patterns) == 1],
          [for list in [patterns] : { "$or" = list } if length(list) != 1],
      )...))
    ])
  }

  service_alarm_catalog = merge([
    for label, service in local.service : merge(
      {
        "${label}_cpu"            = { namespace = "AWS/ECS", metric = "CPUUtilization", threshold = 90, text = "The service ${service.name} is busy. Raise copies.max or vcpus, or look for a loop in the logs." }
        "${label}_memory"         = { namespace = "AWS/ECS", metric = "MemoryUtilization", threshold = 90, text = "The service ${service.name} is short of memory. When a copy reaches the limit AWS stops it. Raise memory_mib, or look for a leak." }
        "${label}_running_copies" = { namespace = "ECS/ContainerInsights", metric = "RunningTaskCount", threshold = null, below = true, text = "The service ${service.name} runs too few copies. Look at its events in ECS and at the logs." }
      },
      length(service.ebs) == 0 ? {} : { "${label}_volume_space" = { namespace = "AWS/ECS", metric = "EBSFilesystemUtilization", threshold = 80, text = "The volumes of ${service.name} are nearly full. Raise size_gib: new copies get larger volumes." } },
    )
  ]...)

  service_alarm_dimensions = merge([
    for label, service in local.service : { for alarm in ["cpu", "memory", "running_copies", "volume_space"] : "${label}_${alarm}" => { ClusterName = local.cluster.name, ServiceName = service.name } }
  ]...)

  alarm_catalog = merge(
    { for key, alarm in local.service_alarm_catalog : key => merge({ below = false }, alarm, { dimensions = local.service_alarm_dimensions[key] }) },
    { for key, alarm in local.cluster_alarm_catalog : key => merge({ below = false }, alarm) },
  )

  alarm_keys = keys(local.alarm_catalog)

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = alarm.text
      namespace           = alarm.namespace
      metric_name         = alarm.metric
      dimensions          = alarm.dimensions
      statistic           = "Average"
      period              = 300
      evaluation_periods  = 3
      datapoints_to_alarm = 3
      comparison_operator = alarm.below ? "LessThanThreshold" : "GreaterThanThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      treat_missing_data  = alarm.below ? "breaching" : "notBreaching"
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.threshold != null || contains(keys(var.alarms.thresholds), key))
  }
}

locals {
  cluster = {
    arn  = var.existing_cluster == null ? one(aws_ecs_cluster.this[*].arn) : var.existing_cluster.arn
    id   = var.existing_cluster == null ? one(aws_ecs_cluster.this[*].id) : var.existing_cluster.arn
    name = var.existing_cluster == null ? local.rendered_name : element(split("/", var.existing_cluster.arn), -1)
  }

  capacity_providers = merge(
    var.cluster_details.capacity_providers,
    { for label in keys(var.managed_servers) : label => { name = "${local.rendered_name}-${label}", runs_on = "managed_servers" } },
    { for label in keys(var.own_servers) : label => { name = "${local.rendered_name}-${label}", runs_on = "own_servers" } },
    { fargate = { name = "FARGATE", runs_on = "fargate" }, fargate_spot = { name = "FARGATE_SPOT", runs_on = "fargate" } },
  )

  default_kinds = distinct([for label in keys(var.cluster.default_capacity) : lookup(local.capacity_providers, label, { name = "unknown", runs_on = "unknown" }).runs_on])

  shell_logs = var.existing_cluster != null ? var.cluster_details.shell_logs : var.cluster.shell_logs ? { log_group_arn = one(module.shell_log_group[*].arn), kms_key_arn = var.kms_key_arn } : null

  server_labels     = concat(keys(var.managed_servers), keys(var.own_servers))
  server_subnets    = { for label, servers in var.managed_servers : label => [for index in range(length(servers.subnet_ids)) : "${label}:${index}"] }
  server_subnet_ids = merge([for label, servers in var.managed_servers : { for index, id in servers.subnet_ids : "${label}:${index}" => id }]...)

  server_limits = {
    for label, servers in var.managed_servers : label => [
      for on in [servers.vcpus != null || servers.memory_gib != null || servers.gpus != null || length(servers.instance_types) > 0] : {
        vcpus      = servers.vcpus == null ? { min = 1, max = null } : servers.vcpus
        memory_gib = servers.memory_gib == null ? { min = 1, max = null } : servers.memory_gib
      } if on
    ]
  }

  infrastructure_role_arn = var.managed_server_roles.infrastructure_role != null ? var.managed_server_roles.infrastructure_role.arn : one(module.infrastructure_role[*].arn)
  server_role_arn         = var.managed_server_roles.server_role != null ? var.managed_server_roles.server_role.arn : one(module.server_role[*].arn)

  pass_server_role_statements = [
    { Sid = "PassServerRole", Effect = "Allow", Action = ["iam:PassRole"], Resource = [local.server_role_arn], Condition = { StringLike = { "iam:PassedToService" = ["ec2.*"] } } },
    { Sid = "PassNoOtherRole", Effect = "Deny", Action = ["iam:PassRole"], NotResource = [local.server_role_arn] },
  ]

  daemon_servers   = { for label, daemon in var.daemons : label => sort(daemon.servers == null ? keys(var.managed_servers) : daemon.servers) }
  daemon_role_arns = { for label, daemon in var.daemons : label => daemon.role == null ? module.daemon_role[label].arn : daemon.role.arn }

  daemon_needs = {
    for label, daemon in var.daemons : label => {
      repositories = [for parts in [try(regex(local.repository_pattern, daemon.image), [])] : "arn:${local.partition}:ecr:${parts[1]}:${parts[0]}:repository/${parts[2]}" if length(parts) == 3]
      secrets      = distinct([for arn in values(daemon.secrets) : join(":", slice(split(":", arn), 0, 7)) if can(regex(":secretsmanager:", arn))])
      parameters   = distinct([for arn in values(daemon.secrets) : arn if can(regex(":ssm:", arn))])
      keys         = length(daemon.secrets) == 0 ? [] : distinct(concat(var.kms_key_arn[*], daemon.secrets_kms_key_arns))
    }
  }

  daemon_execution_statements = {
    for label, needs in local.daemon_needs : label => concat(
      [for on in [var.daemons[label].logs.create] : { Sid = "WriteLogs", Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/ecs/${local.rendered_name}/daemon-${label}:*"] } if on],
      [{ Sid = "SignInToImages", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = ["*"] }],
      [for arns in [needs.repositories] : { Sid = "PullImages", Effect = "Allow", Action = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.secrets] : { Sid = "ReadSecrets", Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.parameters] : { Sid = "ReadParameters", Effect = "Allow", Action = ["ssm:GetParameters"], Resource = arns } if length(arns) > 0],
      [for arns in [needs.keys] : { Sid = "DecryptSecrets", Effect = "Allow", Action = ["kms:Decrypt"], Resource = arns, Condition = { StringLike = { "kms:ViaService" = ["secretsmanager.*.${local.dns_suffix}", "ssm.*.${local.dns_suffix}"] } } } if length(arns) > 0],
    )
  }

  cluster_alert_patterns = merge(
    length(local.server_labels) == 0 ? {} : {
      server_unhealthy = { "detail-type" = ["ECS Container Instance Health Change"], detail = { overallStatus = ["IMPAIRED"] } }
    },
    length(var.daemons) == 0 ? {} : {
      daemon_not_started = { "detail-type" = ["ECS Daemon Service Action"], detail = { eventName = ["DAEMON_TASK_START_IMPAIRED"] } }
      daemon_rollback    = { "detail-type" = ["ECS Daemon Deployment State Change"], detail = { eventName = ["DAEMON_DEPLOYMENT_ROLLBACK_IN_PROGRESS", "DAEMON_DEPLOYMENT_ROLLBACK_FAILED"] } }
    },
  )

  cluster_alarm_catalog = merge(
    length(local.server_labels) == 0 ? {} : {
      cluster_cpu = {
        namespace  = "AWS/ECS"
        metric     = "CPUUtilization"
        threshold  = 90
        dimensions = { ClusterName = local.rendered_name }
        text       = "The servers of the cluster ${local.rendered_name} are busy. Look for a task that uses too much, or let the services and servers scale."
      }
      cluster_memory = {
        namespace  = "AWS/ECS"
        metric     = "MemoryUtilization"
        threshold  = 90
        dimensions = { ClusterName = local.rendered_name }
        text       = "The servers of the cluster ${local.rendered_name} are short of memory. Look for a task that uses too much, or take larger servers."
      }
    },
    {
      for label in keys(var.own_servers) : "${label}_full" => {
        namespace  = "AWS/ECS/ManagedScaling"
        metric     = "CapacityProviderReservation"
        threshold  = 100
        dimensions = { ClusterName = local.rendered_name, CapacityProviderName = local.capacity_providers[label].name }
        text       = "Tasks wait for servers in ${local.capacity_providers[label].name}, and the Auto Scaling group does not grow. Raise its max_size, or look at its activity for failed starts."
      }
    },
    {
      for key in ["cluster_disk"] : key => {
        namespace  = "ECS/ContainerInsights"
        metric     = "InstanceDataFilesystemUtilization"
        threshold  = 85
        dimensions = { ClusterName = local.rendered_name }
        text       = "The data disks of the servers of ${local.rendered_name} are nearly full. Raise disk_size_gib: new servers get it."
      } if var.cluster.container_insights != "off" && length(var.managed_servers) > 0
    },
    {
      for label in keys(var.daemons) : "${label}_daemon_memory" => {
        namespace  = "AWS/ECS"
        metric     = "MemoryUtilization"
        threshold  = 90
        dimensions = { ClusterName = local.rendered_name, ServiceName = "daemon:${local.rendered_name}-${label}" }
        text       = "The daemon ${local.rendered_name}-${label} is short of memory. When it reaches the limit it stops, and AWS replaces the server. Raise its memory."
      }
    },
  )
}
