locals {
  # The harness prefixes the workload identity it creates with harness_.
  workload_identity_arns = [
    "${local.agentcore_arn}:workload-identity-directory/default",
    "${local.agentcore_arn}:workload-identity-directory/default/workload-identity/harness_${local.harness_name}-*",
  ]

  # Statements follow the AWS sample execution role policy, with the model, memory and gateway statements
  # narrowed to what the caller configured. The for ... if form keeps each statement's own type.
  harness_statements = concat(
    [
      {
        Sid      = "XRayTracing"
        Effect   = "Allow"
        Action   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords", "xray:GetSamplingRules", "xray:GetSamplingTargets"]
        Resource = "*"
      },
      {
        Sid      = "LogGroups"
        Effect   = "Allow"
        Action   = ["logs:CreateLogGroup", "logs:DescribeLogStreams"]
        Resource = "arn:${local.partition}:logs:${local.region}:${local.account}:log-group:/aws/bedrock-agentcore/runtimes/*"
      },
      {
        Sid      = "DescribeLogGroups"
        Effect   = "Allow"
        Action   = ["logs:DescribeLogGroups"]
        Resource = "arn:${local.partition}:logs:${local.region}:${local.account}:log-group:*"
      },
      {
        Sid      = "LogStreams"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "arn:${local.partition}:logs:${local.region}:${local.account}:log-group:/aws/bedrock-agentcore/runtimes/*:log-stream:*"
      },
      {
        Sid      = "LogResourcePolicy"
        Effect   = "Allow"
        Action   = ["logs:PutResourcePolicy"]
        Resource = "*"
      },
      {
        Sid       = "PublishMetrics"
        Effect    = "Allow"
        Action    = ["cloudwatch:PutMetricData"]
        Resource  = "*"
        Condition = { StringEquals = { "cloudwatch:namespace" = "bedrock-agentcore" } }
      },
      {
        Sid      = "WorkloadIdentity"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:GetWorkloadAccessToken", "bedrock-agentcore:GetWorkloadAccessTokenForJWT"]
        Resource = local.workload_identity_arns
      },
    ],
    [for statement in [
      {
        Sid      = "InvokeModel"
        Effect   = "Allow"
        Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
        Resource = var.model.invoke_arns
      },
    ] : statement if var.model.provider == "bedrock" || startswith(var.model.id, "bedrock/")],
    [for statement in [
      {
        Sid      = "MantleInference"
        Effect   = "Allow"
        Action   = ["bedrock-mantle:CreateInference"]
        Resource = "arn:${local.partition}:bedrock-mantle:${local.region}:${local.account}:project/default"
      },
      {
        Sid      = "MantleBearerToken"
        Effect   = "Allow"
        Action   = ["bedrock-mantle:CallWithBearerToken"]
        Resource = "*"
      },
    ] : statement if var.model.provider == "bedrock" && local.api_format != "converse_stream"],
    [for statement in [
      {
        Sid      = "ApplyGuardrail"
        Effect   = "Allow"
        Action   = ["bedrock:ApplyGuardrail"]
        Resource = try(var.guardrail.arn, null)
      },
    ] : statement if var.guardrail != null],
    [for statement in [
      {
        Sid      = "DecryptGuardrail"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = try(var.guardrail.kms_key_arn, null)
      },
    ] : statement if try(var.guardrail.kms_key_arn, null) != null],
    [for statement in [
      {
        Sid      = "ReadApiKey"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:GetResourceApiKey"]
        Resource = concat(["${local.agentcore_arn}:token-vault/default", try(coalesce(var.model.api_key_arn), "")], local.workload_identity_arns)
      },
      {
        Sid      = "ReadApiKeySecret"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = ["arn:${local.partition}:secretsmanager:${local.region}:${local.account}:secret:bedrock-agentcore-identity!default/apikey/${try(reverse(split("/", var.model.api_key_arn))[0], "")}-*"]
      },
    ] : statement if var.model.api_key_arn != null],
    [for statement in [
      {
        Sid      = "Memory"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:CreateEvent", "bedrock-agentcore:DeleteEvent", "bedrock-agentcore:GetEvent", "bedrock-agentcore:ListEvents", "bedrock-agentcore:RetrieveMemoryRecords"]
        Resource = var.memory.mode == "existing" ? var.memory.arn : "${local.agentcore_arn}:memory/${local.harness_name}-*"
      },
    ] : statement if var.memory.mode != "disabled"],
    [for statement in [
      {
        Sid      = "InvokeGateway"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:InvokeGateway"]
        Resource = try(local.gateway.gateway_arn, null)
      },
    ] : statement if var.gateway.create],
    # The managed image comes from ECR Public in public mode and from a private AWS repository in a VPC.
    [for statement in [
      {
        Sid      = "PullPublicImage"
        Effect   = "Allow"
        Action   = ["ecr-public:GetAuthorizationToken", "sts:GetServiceBearerToken"]
        Resource = "*"
      },
    ] : statement if var.network == null],
    [for statement in [
      {
        Sid      = "PullManagedImage"
        Effect   = "Allow"
        Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
        Resource = "arn:${local.partition}:ecr:${local.region}:*:repository/harness-*"
      },
      {
        Sid      = "PullManagedImageToken"
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
    ] : statement if var.network != null],
  )
}

resource "aws_iam_role" "harness" {
  name                 = "${local.id}-harness"
  description          = "Execution role of the AgentCore harness ${local.harness_name}."
  permissions_boundary = var.permissions_boundary_arn

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "AllowAgentCore"
        Effect    = "Allow"
        Principal = { Service = "bedrock-agentcore.amazonaws.com" }
        Action    = "sts:AssumeRole"
        Condition = {
          StringEquals = { "aws:SourceAccount" = local.account }
          ArnLike      = { "aws:SourceArn" = "${local.agentcore_arn}:*" }
        }
      },
    ]
  })

  tags = merge(local.tags, { Name = "${local.rendered_name}-harness" })
}

resource "aws_iam_role_policy" "harness" {
  name   = "harness"
  role   = aws_iam_role.harness.id
  policy = jsonencode({ Version = "2012-10-17", Statement = local.harness_statements })
}
