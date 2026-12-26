locals {
  rendered_name  = "${var.application}-${var.environment}-${var.name}"
  connector_full = "${local.rendered_name}-microvm"
  connector_name = length(local.connector_full) <= 64 ? local.connector_full : "${substr(local.connector_full, 0, 58)}-${substr(md5(local.connector_full), 0, 5)}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  account_id        = data.aws_caller_identity.current.account_id
  partition         = data.aws_partition.current.partition
  region            = data.aws_region.current.region
  managed_connector = "arn:${local.partition}:lambda:${local.region}:aws:network-connector:aws-network-connector"

  own_connector = var.network == null ? false : var.network.connector == null
  connector_arn = local.own_connector ? one(aws_lambdacore_network_connector.this[*].arn) : try(var.network.connector.arn, null)

  own_build_role     = var.build_role == null ? false : length(var.build_role.managed_policy_arns) + length(var.build_role.inline_policies) == 0
  own_execution_role = var.execution_role == null ? false : length(var.execution_role.managed_policy_arns) + length(var.execution_role.inline_policies) == 0
  execution_role_arn = local.own_execution_role ? var.execution_role.arn : one(module.execution_role[*].arn)

  log_group_name = "/aws/lambda-microvms/${local.rendered_name}"

  log_statements = {
    WriteLogs = {
      actions   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:PutLogEvents"]
      resources = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:${local.log_group_name}:*"]
    }
  }

  build_statements = merge(
    {
      ReadCode = { actions = ["s3:GetObject"], resources = ["arn:${local.partition}:s3:::${var.code.bucket}/${var.code.key}"] }
    },
    {
      for arn in var.code.kms_key_arn[*] : "ReadCodeKey" => { actions = ["kms:Decrypt"], resources = [arn] }
    },
    {
      for arns in [var.ecr_repository_arns] : "ReadImages" => {
        actions   = ["ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage"]
        resources = arns
      } if length(arns) > 0
    },
    {
      for arns in [var.ecr_repository_arns] : "LogInToRegistry" => { actions = ["ecr:GetAuthorizationToken"], resources = ["*"] } if length(arns) > 0
    },
  )

  connector_statements = {
    CreateNetworkCards = {
      actions = ["ec2:CreateNetworkInterface"]
      resources = concat(
        ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"],
        [for id in try(var.network.subnet_ids, []) : "arn:${local.partition}:ec2:${local.region}:*:subnet/${id}"],
        [for id in try(var.network.security_group_ids, []) : "arn:${local.partition}:ec2:${local.region}:*:security-group/${id}"],
      )
      conditions = []
    }
    TagNetworkCards = {
      actions    = ["ec2:CreateTags"]
      resources  = ["arn:${local.partition}:ec2:${local.region}:${local.account_id}:network-interface/*"]
      conditions = [{ test = "StringEquals", variable = "ec2:ManagedResourceOperator", values = ["network-connectors.lambda.amazonaws.com"] }]
    }
  }

  run_parameters = {
    imageIdentifier          = aws_lambdamicrovms_image.this.arn
    executionRoleArn         = local.execution_role_arn
    ingressNetworkConnectors = ["${local.managed_connector}:HTTP_INGRESS"]
    egressNetworkConnectors  = [var.network == null ? "${local.managed_connector}:INTERNET_EGRESS" : local.connector_arn]
    logging                  = var.logs.create ? jsondecode(jsonencode({ cloudWatch = { logGroup = local.log_group_name } })) : jsondecode(jsonencode({ disabled = {} }))
  }

  runner_policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{
        Sid    = "RunMicroVms"
        Effect = "Allow"
        Action = [
          "lambda:RunMicrovm", "lambda:GetMicrovm", "lambda:SuspendMicrovm", "lambda:ResumeMicrovm", "lambda:TerminateMicrovm",
          "lambda:CreateMicrovmAuthToken", "lambda:GetMicrovmImage",
        ]
        Resource = [aws_lambdamicrovms_image.this.arn]
      }],
      [{
        Sid       = "PassExecutionRole"
        Effect    = "Allow"
        Action    = ["iam:PassRole"]
        Resource  = [local.execution_role_arn]
        Condition = { StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" } }
      }],
      [for network in var.network[*] : {
        Sid      = "PassNetworkConnector"
        Effect   = "Allow"
        Action   = ["lambda:PassNetworkConnector"]
        Resource = [local.connector_arn, "${local.connector_arn}:*"]
      }],
    )
  })
}
