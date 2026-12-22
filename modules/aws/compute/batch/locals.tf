locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  log_group_name = "/aws/batch/${local.rendered_name}"

  # Execution role name is truncated with a hash when the rendered name is long (standard 12).
  execution_role_full_name = "${local.rendered_name}-batch-exec"
  execution_role_name      = length(local.execution_role_full_name) > 64 ? "${substr(local.execution_role_full_name, 0, 58)}-${substr(md5(local.execution_role_full_name), 0, 5)}" : local.execution_role_full_name

  # Repository ARNs for every ECR image, so the execution role pulls only those repositories.
  ecr_repository_arns = distinct([
    for image in values(var.job_definitions)[*].image : format(
      "arn:%s:ecr:%s:%s:repository/%s",
      data.aws_partition.current.partition,
      regex("^[0-9]{12}\\.dkr\\.ecr\\.([a-z0-9-]+)\\.amazonaws\\.com/", image)[0],
      regex("^([0-9]{12})\\.dkr\\.ecr\\.", image)[0],
      regex("\\.amazonaws\\.com/(.+?)(:[^:/]+|@sha256:[a-f0-9]+)?$", image)[0],
    ) if can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com/", image))
  ])

  secret_arns          = distinct(flatten([for definition in values(var.job_definitions) : values(definition.secrets)]))
  secrets_manager_arns = [for arn in local.secret_arns : arn if can(regex(":secretsmanager:", arn))]
  ssm_parameter_arns   = [for arn in local.secret_arns : arn if can(regex(":ssm:", arn))]

  execution_policy = jsonencode({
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
          Sid    = "WriteJobLogs"
          Effect = "Allow"
          Action = ["logs:CreateLogStream", "logs:PutLogEvents"]
          Resource = [
            "${trimsuffix(aws_cloudwatch_log_group.this["this"].arn, ":*")}:*",
          ]
        },
      ],
      length(local.ecr_repository_arns) == 0 ? [] : [{
        Sid    = "PullJobImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:BatchGetImage",
          "ecr:GetDownloadUrlForLayer",
        ]
        Resource = local.ecr_repository_arns
      }],
      length(local.secrets_manager_arns) == 0 ? [] : [{
        Sid      = "ReadJobSecrets"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = local.secrets_manager_arns
      }],
      length(local.ssm_parameter_arns) == 0 ? [] : [{
        Sid      = "ReadJobParameters"
        Effect   = "Allow"
        Action   = ["ssm:GetParameters"]
        Resource = local.ssm_parameter_arns
      }],
    )
  })

  # Container properties as a plain map, with null keys dropped so the JSON carries no nulls.
  container_properties = {
    for key, definition in var.job_definitions : key => jsonencode({
      for field, value in {
        image                  = definition.image
        command                = length(definition.command) > 0 ? definition.command : null
        jobRoleArn             = definition.job_role_arn
        executionRoleArn       = aws_iam_role.execution.arn
        readonlyRootFilesystem = definition.readonly_root_filesystem
        resourceRequirements = [
          { type = "VCPU", value = tostring(definition.vcpu) },
          { type = "MEMORY", value = tostring(definition.memory_mib) },
        ]
        ephemeralStorage = { sizeInGiB = definition.ephemeral_storage_gib }
        networkConfiguration = {
          assignPublicIp = definition.assign_public_ip ? "ENABLED" : "DISABLED"
        }
        fargatePlatformConfiguration = { platformVersion = definition.platform_version }
        environment                  = [for name, value in definition.environment : { name = name, value = value }]
        secrets                      = [for name, arn in definition.secrets : { name = name, valueFrom = arn }]
        logConfiguration = {
          logDriver = "awslogs"
          options = {
            "awslogs-group"         = aws_cloudwatch_log_group.this["this"].name
            "awslogs-region"        = data.aws_region.current.id
            "awslogs-stream-prefix" = key
          }
        }
      } : field => value if value != null
    })
  }
}
