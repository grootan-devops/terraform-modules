resource "terraform_data" "region" {
  input = data.aws_region.current.region

  lifecycle {
    ignore_changes = [input]
  }
}

locals {
  agentcore_trust = {
    "bedrock-agentcore.amazonaws.com" = {
      source_accounts = [local.account_id]
      source_arns     = ["${local.agentcore_arn}:*"]
    }
  }

  model_actions = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
  uses_mantle   = local.is_harness && contains(["responses", "chat_completions"], var.model == null ? "" : var.model.provider == "bedrock" ? coalesce(var.model.api_format, "converse_stream") : "")
  calls_bedrock = var.model == null ? false : (var.model.provider == "bedrock" && !local.uses_mantle) || startswith(var.model.id, "bedrock/")

  image_uri     = local.is_harness ? var.container == null ? null : var.container.image_uri : var.runtime.image_uri
  image_parts   = try(regex("^([0-9]{12})\\.dkr\\.ecr\\.([a-z0-9-]+)\\.[^/]+/([^:@]+)", local.image_uri), null)
  identity_arns = ["${local.agentcore_arn}:workload-identity-directory/default", "${local.agentcore_arn}:workload-identity-directory/default/workload-identity/${local.is_harness ? "harness_" : ""}${local.agent_name}-*"]
  log_group_arn = "arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:/aws/bedrock-agentcore/runtimes/${local.is_harness ? "harness_" : ""}${local.agent_name}-*"
  secret_keys   = distinct([for key in values(local.api_keys) : key.kms_key_arn if key.kms_key_arn != null])

  guardrail_keys = var.guardrail == null ? [] : [for key in [var.guardrail.kms_key_arn] : key if key != null]

  base_statements = [
    {
      Sid      = "FindLogGroups"
      Effect   = "Allow"
      Action   = ["logs:DescribeLogGroups"]
      Resource = ["arn:${local.partition}:logs:${local.region}:${local.account_id}:log-group:*"]
    },
    {
      Sid      = "WriteLogs"
      Effect   = "Allow"
      Action   = ["logs:CreateLogGroup", "logs:CreateLogStream", "logs:DescribeLogStreams", "logs:PutLogEvents"]
      Resource = [local.log_group_arn, "${local.log_group_arn}:log-stream:*"]
    },
    {
      Sid      = "LetTracesIn"
      Effect   = "Allow"
      Action   = ["logs:PutResourcePolicy"]
      Resource = local.is_harness ? ["*"] : [local.log_group_arn, "${local.log_group_arn}:log-stream:*"]
    },
    {
      Sid      = "WriteTraces"
      Effect   = "Allow"
      Action   = ["xray:GetSamplingRules", "xray:GetSamplingTargets", "xray:PutTelemetryRecords", "xray:PutTraceSegments"]
      Resource = ["*"]
    },
    {
      Sid      = "GetIdentity"
      Effect   = "Allow"
      Action   = ["bedrock-agentcore:GetWorkloadAccessToken", "bedrock-agentcore:GetWorkloadAccessTokenForJWT"]
      Resource = local.identity_arns
    },
  ]

  metric_statements = [{
    Sid       = "WriteMetrics"
    Effect    = "Allow"
    Action    = ["cloudwatch:PutMetricData"]
    Resource  = ["*"]
    Condition = { StringEquals = { "cloudwatch:namespace" = "bedrock-agentcore" } }
  }]

  possible_statements = {
    CallModel = {
      on        = local.calls_bedrock
      actions   = local.model_actions
      resources = lookup(local.model_arns, "agent", [])
    }
    CallMantle = {
      on        = local.uses_mantle
      actions   = ["bedrock-mantle:CreateInference"]
      resources = ["arn:${local.partition}:bedrock-mantle:${local.region}:${local.account_id}:project/default"]
    }
    LogInToMantle = {
      on        = local.uses_mantle
      actions   = ["bedrock-mantle:CallWithBearerToken"]
      resources = ["*"]
    }
    UseGuardrail = {
      on        = var.guardrail != null
      actions   = ["bedrock:ApplyGuardrail"]
      resources = var.guardrail == null ? [] : [var.guardrail.arn, "arn:${local.partition}:bedrock:*:${split(":", var.guardrail.arn)[4]}:guardrail-profile/*"]
    }
    DecryptGuardrail = {
      on        = length(local.guardrail_keys) > 0
      actions   = ["kms:Decrypt"]
      resources = local.guardrail_keys
    }
    CallGateways = {
      on        = length(local.gateway_arns) > 0
      actions   = ["bedrock-agentcore:InvokeGateway"]
      resources = values(local.gateway_arns)
    }
    UseBrowser = {
      on = var.browser != null
      actions = [
        "bedrock-agentcore:ConnectBrowserAutomationStream", "bedrock-agentcore:ConnectBrowserLiveViewStream", "bedrock-agentcore:GetBrowserSession", "bedrock-agentcore:ListBrowserSessions",
        "bedrock-agentcore:StartBrowserSession", "bedrock-agentcore:StopBrowserSession", "bedrock-agentcore:UpdateBrowserStream",
      ]
      resources = [local.aws_browser ? "${local.aws_tool_arn}browser/*" : local.browser_arn]
    }
    RunCode = {
      on = var.code_interpreter != null
      actions = [
        "bedrock-agentcore:GetCodeInterpreterSession", "bedrock-agentcore:InvokeCodeInterpreter", "bedrock-agentcore:ListCodeInterpreterSessions",
        "bedrock-agentcore:StartCodeInterpreterSession", "bedrock-agentcore:StopCodeInterpreterSession",
      ]
      resources = [local.aws_sandbox ? "${local.aws_tool_arn}code-interpreter/*" : local.sandbox_arn]
    }
    GetApiKeys = {
      on        = length(local.api_keys) > 0
      actions   = ["bedrock-agentcore:GetResourceApiKey"]
      resources = concat(["${local.agentcore_arn}:token-vault/default"], local.identity_arns, values(aws_bedrockagentcore_api_key_credential_provider.this)[*].credential_provider_arn)
    }
    ReadSecrets = {
      on        = length(local.api_keys) > 0
      actions   = ["secretsmanager:GetSecretValue"]
      resources = distinct([for key in values(local.api_keys) : key.secret_arn])
    }
    PullImage = {
      on        = local.image_parts != null
      actions   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      resources = [for parts in [local.image_parts] : "arn:${local.partition}:ecr:${parts[1]}:${parts[0]}:repository/${parts[2]}" if parts != null]
    }
    PullAwsImage = {
      on        = local.is_harness && var.network != null
      actions   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
      resources = ["arn:${local.partition}:ecr:${local.region}:*:repository/harness-*"]
    }
    LogInToEcr = {
      on        = local.image_parts != null || (local.is_harness && var.network != null)
      actions   = ["ecr:GetAuthorizationToken"]
      resources = ["*"]
    }
    PullPublicImage = {
      on        = local.is_harness && (var.network == null || startswith(var.container == null ? "" : var.container.image_uri, "public.ecr.aws/"))
      actions   = ["ecr-public:GetAuthorizationToken", "sts:GetServiceBearerToken"]
      resources = ["*"]
    }
    ReadSkills = {
      on        = length(local.skills.s3) > 0
      actions   = ["s3:GetObject"]
      resources = [for skill in values(local.skills.s3) : "arn:${local.partition}:s3:::${skill.bucket}/${skill.prefix}*"]
    }
    FindSkills = {
      on        = length(local.skills.s3) > 0
      actions   = ["s3:ListBucket"]
      resources = distinct([for skill in values(local.skills.s3) : "arn:${local.partition}:s3:::${skill.bucket}"])
    }
  }

  decrypt_statements = [
    for sid, use in {
      DecryptSecrets = { service = "secretsmanager", keys = local.secret_keys, actions = ["kms:Decrypt"] }
      DecryptSkills  = { service = "s3", keys = distinct([for skill in values(local.skills.s3) : skill.kms_key_arn if skill.kms_key_arn != null]), actions = ["kms:Decrypt"] }
      UseMemoryKeys  = { service = "bedrock-agentcore", keys = local.memory_keys, actions = ["kms:Decrypt", "kms:GenerateDataKey"] }
      } : {
      Sid       = sid
      Effect    = "Allow"
      Action    = use.actions
      Resource  = use.keys
      Condition = { StringLike = { "kms:ViaService" = "${use.service}.*.${data.aws_partition.current.dns_suffix}" } }
    } if length(use.keys) > 0
  ]

  role_statements = concat(
    local.base_statements,
    local.metric_statements,
    [for sid, statement in local.possible_statements : { Sid = sid, Effect = "Allow", Action = statement.actions, Resource = statement.resources } if statement.on],
    local.memory_statements,
    local.decrypt_statements,
  )

  role_policies = merge(
    { for name, policy in var.inline_policies : name => { json = policy } },
    { run-agent = { json = jsonencode({ Version = "2012-10-17", Statement = local.role_statements }) } },
  )
}

module "role" {
  source = "../../../security/iam/role"
  count  = var.role == null ? 1 : 0

  application              = var.application
  environment              = var.environment
  name                     = "${var.name}-agent-run-${terraform_data.region.output}"
  description              = "What the agent ${local.rendered_name} may do."
  tags                     = var.tags
  trusted_services         = ["bedrock-agentcore.amazonaws.com"]
  trust_conditions         = local.is_harness ? { "bedrock-agentcore.amazonaws.com" = { source_accounts = [local.account_id], source_arns = [] } } : local.agentcore_trust
  managed_policy_arns      = var.managed_policy_arns
  permissions_boundary_arn = var.permissions_boundary_arn

  inline_policies = local.role_policies
}

resource "time_sleep" "role_rights" {
  count = var.role == null ? 1 : 0

  create_duration = "30s"

  triggers = {
    role   = module.role[0].unique_id
    rights = sha256(jsonencode([local.role_policies, var.managed_policy_arns, var.permissions_boundary_arn]))
  }

  depends_on = [module.role]
}
