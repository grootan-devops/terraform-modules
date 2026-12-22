locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  exec_log_group_name = "/ecs/${local.rendered_name}/exec"

  service_log_group_names = { for key, service in var.services : key => "/ecs/${local.rendered_name}/${key}" }

  # Fargate capacity providers enabled on the cluster.
  capacity_providers = concat(
    var.capacity.fargate ? ["FARGATE"] : [],
    var.capacity.fargate_spot ? ["FARGATE_SPOT"] : [],
  )

  # A service without its own strategy copies the cluster default.
  service_capacity_strategy = {
    for key, service in var.services : key => service.capacity_provider_strategy != null ? service.capacity_provider_strategy : var.capacity.default_strategy
  }

  # ECR repositories named by each service's images. Other registries are not granted.
  service_ecr_repository_arns = {
    for key, service in var.services : key => distinct([
      for container in values(service.task.containers) : format(
        "arn:%s:ecr:%s:%s:repository/%s",
        data.aws_partition.current.partition,
        regex("^[0-9]{12}\\.dkr\\.ecr\\.([a-z0-9-]+)\\.amazonaws\\.com/", container.image)[0],
        regex("^([0-9]{12})\\.dkr\\.ecr\\.", container.image)[0],
        regex("\\.amazonaws\\.com/(.+?)(:[^:/]+|@sha256:[a-f0-9]+)?$", container.image)[0],
      ) if can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com/", container.image))
    ])
  }

  service_secret_arns = {
    for key, service in var.services : key => distinct(flatten([for container in values(service.task.containers) : values(container.secrets)]))
  }

  container_definitions = {
    for key, service in var.services : key => jsonencode([
      for name, container in service.task.containers : {
        for field, value in {
          name                   = name
          image                  = container.image
          essential              = container.essential
          command                = length(container.command) > 0 ? container.command : null
          portMappings           = [for port in container.ports : { containerPort = port, protocol = "tcp" }]
          environment            = [for env_name, env_value in container.environment : { name = env_name, value = env_value }]
          secrets                = [for env_name, arn in container.secrets : { name = env_name, valueFrom = arn }]
          readonlyRootFilesystem = container.readonly_root_filesystem
          logConfiguration = {
            logDriver = "awslogs"
            options = {
              "awslogs-group"         = aws_cloudwatch_log_group.service[key].name
              "awslogs-region"        = data.aws_region.current.region
              "awslogs-stream-prefix" = name
            }
          }
        } : field => value if value != null
      }
    ])
  }

  task_execution_policy = {
    for key, service in var.services : key => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [
          {
            Sid      = "AuthenticateToEcr"
            Effect   = "Allow"
            Action   = ["ecr:GetAuthorizationToken"]
            Resource = "*"
          },
          {
            Sid    = "WriteServiceLogs"
            Effect = "Allow"
            Action = ["logs:CreateLogStream", "logs:PutLogEvents"]
            Resource = [
              "${trimsuffix(aws_cloudwatch_log_group.service[key].arn, ":*")}:*",
            ]
          },
        ],
        length(local.service_ecr_repository_arns[key]) == 0 ? [] : [{
          Sid    = "PullServiceImages"
          Effect = "Allow"
          Action = [
            "ecr:BatchCheckLayerAvailability",
            "ecr:BatchGetImage",
            "ecr:GetDownloadUrlForLayer",
          ]
          Resource = local.service_ecr_repository_arns[key]
        }],
        length([for arn in local.service_secret_arns[key] : arn if can(regex(":secretsmanager:", arn))]) == 0 ? [] : [{
          Sid      = "ReadSecretsManagerSecrets"
          Effect   = "Allow"
          Action   = ["secretsmanager:GetSecretValue"]
          Resource = [for arn in local.service_secret_arns[key] : arn if can(regex(":secretsmanager:", arn))]
        }],
        length([for arn in local.service_secret_arns[key] : arn if can(regex(":ssm:", arn))]) == 0 ? [] : [{
          Sid      = "ReadSsmParameters"
          Effect   = "Allow"
          Action   = ["ssm:GetParameters"]
          Resource = [for arn in local.service_secret_arns[key] : arn if can(regex(":ssm:", arn))]
        }],
        length(service.secret_kms_key_arns) == 0 ? [] : [{
          Sid      = "DecryptSecretKeys"
          Effect   = "Allow"
          Action   = ["kms:Decrypt"]
          Resource = service.secret_kms_key_arns
        }],
      )
    })
  }

  task_exec_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "EcsExecChannel"
        Effect = "Allow"
        Action = [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel",
          "ssmmessages:OpenDataChannel",
        ]
        Resource = "*"
      },
      {
        Sid      = "EcsExecKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = var.kms_key_arn
      },
      {
        Sid    = "EcsExecLogs"
        Effect = "Allow"
        Action = ["logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
        Resource = [
          "${trimsuffix(aws_cloudwatch_log_group.exec["this"].arn, ":*")}:*",
        ]
      },
    ]
  })

  alarm_definitions = merge([
    for key, service in var.services : {
      "${key}_cpu_utilization" = {
        description         = "ECS service ${local.rendered_name}-${key} average CPU is at or above the threshold. Check for a traffic spike, a slow dependency or a task size that is too small, and scale or resize the service."
        namespace           = "AWS/ECS"
        metric_name         = "CPUUtilization"
        dimensions          = { ClusterName = aws_ecs_cluster.this.name, ServiceName = aws_ecs_service.this[key].name }
        statistic           = "Average"
        period              = 60
        evaluation_periods  = 5
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, "${key}_cpu_utilization", 85)
        treat_missing_data  = "notBreaching"
      }
      "${key}_memory_utilization" = {
        description         = "ECS service ${local.rendered_name}-${key} average memory is at or above the threshold. Check for a memory leak or a task size that is too small, and resize the task or fix the leak."
        namespace           = "AWS/ECS"
        metric_name         = "MemoryUtilization"
        dimensions          = { ClusterName = aws_ecs_cluster.this.name, ServiceName = aws_ecs_service.this[key].name }
        statistic           = "Average"
        period              = 60
        evaluation_periods  = 5
        comparison_operator = "GreaterThanOrEqualToThreshold"
        threshold           = lookup(var.alarms.thresholds, "${key}_memory_utilization", 85)
        treat_missing_data  = "notBreaching"
      }
    }
  ]...)

  alarms = var.alarms.create ? {
    for key, alarm in local.alarm_definitions : key => alarm if !contains(var.alarms.disabled, key)
  } : {}
}
