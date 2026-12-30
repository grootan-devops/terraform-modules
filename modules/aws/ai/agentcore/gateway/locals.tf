locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  gateway_name  = coalesce(var.gateway_name, local.rendered_name)
  account_id    = data.aws_caller_identity.current.account_id
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  role_arn      = var.role == null ? module.role[0].arn : var.role.arn

  agentcore_prefix    = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}"
  gateway_arn_pattern = "${local.agentcore_prefix}:gateway/${local.gateway_name}-*"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.gateway_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  tool_search_regions = [
    "ap-northeast-1", "ap-northeast-2", "ap-south-1", "ap-south-2", "ap-southeast-1", "ap-southeast-2", "ca-central-1", "eu-central-1", "eu-north-1",
    "eu-south-1", "eu-south-2", "eu-west-1", "eu-west-2", "eu-west-3", "sa-east-1", "us-east-1", "us-east-2", "us-west-2",
  ]

  web_search_regions = ["ap-northeast-1", "ap-southeast-1", "ap-southeast-2", "eu-central-1", "eu-west-1", "us-east-1", "us-east-2", "us-gov-west-1", "us-west-2"]

  interceptors = [for point in ["request", "response"] : {
    point        = upper(point)
    function_arn = var.interceptors[point].function_arn
    pass_headers = var.interceptors[point].pass_headers
  } if var.interceptors[point] != null]

  policy_engine_prefix   = trimsuffix(substr(replace(local.gateway_name, "-", "_"), 0, 39), "_")
  policy_engine_name     = "${local.policy_engine_prefix}_${substr(md5("${local.gateway_name} ${var.encryption == "customer_key" ? var.kms_key_arn : "aws"}"), 0, 8)}"
  policy_kinds           = { for label, text in var.policies : label => regex("(permit|forbid)\\s*\\(", text)[0] }
  policy_names           = { for label in keys(var.policies) : label => length("${replace(local.gateway_name, "-", "_")}_${label}") <= 48 ? "${replace(local.gateway_name, "-", "_")}_${label}" : "${substr(label, 0, 39)}_${substr(md5("${local.gateway_name} ${label}"), 0, 8)}" }
  policy_validation_mode = var.policy_checks == "strict" ? "FAIL_ON_ANY_FINDINGS" : "IGNORE_ALL_FINDINGS"

  rate_limit_keys = {
    target = "targetName"
    tool   = "toolName"
    caller = var.authorizer == "iam" ? "$.context.iam.principal" : "$.context.jwt.sub"
  }

  key_prefixes = { for label, target in var.targets : label => target.login.prefix != null ? target.login.prefix : target.login.header == null && target.login.query == null ? "Bearer" : null }

  empty_schema_fields = "/\"(description\":\"\"|properties\":{}|required\":\\[\\]),/"

  tools = { for label, target in var.targets : label => {
    for name, tool in try(target.lambda.tools, {}) : name => {
      description = tool.description
      input       = jsondecode(replace(jsonencode(jsondecode(tool.input_schema)), local.empty_schema_fields, ""))
      output      = [for text in compact([tool.output_schema]) : jsondecode(replace(jsonencode(jsondecode(text)), local.empty_schema_fields, ""))]
    }
  } }

  connectors = merge(
    { for label, target in var.targets : label => {
      id      = "bedrock-knowledge-bases"
      enabled = concat(["Retrieve"], target.knowledge_base.agentic == null ? [] : ["AgenticRetrieveStream"])

      configurations = [for configuration in [
        {
          name        = "Retrieve"
          description = target.knowledge_base.description
          visible     = target.knowledge_base.user_context ? ["$.retrievalQuery.text", "$.userContext"] : []
          values = jsonencode(merge(
            { knowledgeBaseId = split("/", target.knowledge_base.arn)[1] },
            { for key, search in { retrievalConfiguration = merge(
              { for name, count in { numberOfResults = target.knowledge_base.results } : name => count if count != null },
              { for name, kind in { rerankingModelType = "NONE" } : name => kind if !target.knowledge_base.rerank },
            ) } : key => { managedSearchConfiguration = search } if length(search) > 0 },
          ))
        },
        {
          name        = "AgenticRetrieveStream"
          description = target.knowledge_base.description
          visible     = target.knowledge_base.user_context ? ["$.messages", "$.userContext"] : []
          values = jsonencode({
            retrievers       = [merge({ configuration = { knowledgeBase = { knowledgeBaseId = split("/", target.knowledge_base.arn)[1] } } }, { for key, text in { description = target.knowledge_base.description } : key => text if text != null })]
            generateResponse = try(target.knowledge_base.agentic.answer, true)
            agenticRetrieveConfiguration = merge(
              { foundationModelType = "MANAGED", rerankingModelType = target.knowledge_base.rerank ? "MANAGED" : "NONE" },
              { for key, count in { maxAgentIteration = try(target.knowledge_base.agentic.max_steps, null) } : key => count if count != null },
            )
          })
        },
      ] : configuration if configuration.name == "Retrieve" || target.knowledge_base.agentic != null]
    } if target.knowledge_base != null },
    { for label, target in var.targets : label => {
      id      = "web-search"
      enabled = null

      configurations = [{
        name        = "WebSearch"
        description = null
        visible     = []
        values = jsonencode({ for key, filter in {
          domainFilter = { for name, domains in { include = target.web_search.include_domains, exclude = target.web_search.exclude_domains } : name => sort(domains) if length(domains) > 0 }
        } : key => filter if length(filter) > 0 })
      }]
    } if target.web_search != null },
  )

  role_targets = { for label, target in var.targets : label => target if target.login.type == "role" }
  api_keys     = [for label in distinct([for target in values(var.targets) : target.login.label if target.login.type == "api_key"]) : { arn = aws_bedrockagentcore_api_key_credential_provider.this[label].credential_provider_arn, secret = var.api_keys[label] }]
  oauth        = [for label in distinct([for target in values(var.targets) : target.login.label if target.login.type == "oauth"]) : { arn = aws_bedrockagentcore_oauth2_credential_provider.this[label].credential_provider_arn, secret = var.oauth_clients[label] }]
  logins       = concat(local.api_keys, local.oauth)

  signed_token_clients = [for label in distinct([for target in values(var.targets) : target.login.label if target.login.grant == "token_exchange"]) : var.oauth_clients[label] if try(var.oauth_clients[label].token_exchange.actor_token == "AWS_IAM_ID_TOKEN_JWT", false)]
  signed_token_uses    = distinct([for client in local.signed_token_clients : client.endpoints == null ? "*" : client.endpoints.token])

  s3_files = [for file in flatten([for target in values(var.targets) : [try(target.lambda.s3, null), try(target.openapi.s3, null), try(target.smithy.s3, null), try(target.mcp_server.s3, null)]]) : file if file != null]

  function_arns = distinct(concat(
    [for target in values(var.targets) : target.lambda.arn if target.lambda != null],
    [for interceptor in local.interceptors : interceptor.function_arn],
  ))

  signed_arns = distinct(flatten([for target in values(var.targets) : target.login.resource_arns]))

  signed_servers = {
    Apis      = { actions = ["execute-api:Invoke"], resources = [for arn in local.signed_arns : arn if strcontains(arn, ":execute-api:")] }
    Functions = { actions = ["lambda:InvokeFunction", "lambda:InvokeFunctionUrl"], resources = [for arn in local.signed_arns : arn if strcontains(arn, ":lambda:")] }
    Gateways  = { actions = ["bedrock-agentcore:InvokeGateway"], resources = [for arn in local.signed_arns : arn if strcontains(arn, ":gateway/")] }
    Runtimes  = { actions = ["bedrock-agentcore:InvokeAgentRuntime"], resources = flatten([for arn in local.signed_arns : [arn, "${arn}/runtime-endpoint/*"] if strcontains(arn, ":runtime/")]) }
  }

  runtime_arns = {
    for type in ["role", "caller"] : type => distinct(flatten([for target in values(var.targets) : [target.runtime.arn, "${target.runtime.arn}/runtime-endpoint/${target.runtime.endpoint}"] if target.runtime != null && target.login.type == type]))
  }

  api_arns = distinct(flatten([for target in values(local.role_targets) : [for path, methods in target.api_gateway.methods : [for method in methods :
    "arn:${local.partition}:execute-api:${local.region}:${local.account_id}:${target.api_gateway.rest_api_id}/${target.api_gateway.stage}/${method}${replace(path, "/\\{[^}]*\\}/", "*")}"
  ]] if target.api_gateway != null]))

  knowledge_base_arns = distinct([for target in values(var.targets) : target.knowledge_base.arn if target.knowledge_base != null])
  workload_identities = ["${local.agentcore_prefix}:workload-identity-directory/default", "${local.agentcore_prefix}:workload-identity-directory/default/workload-identity/${local.gateway_name}-*"]
  via_agentcore       = { "kms:ViaService" = "bedrock-agentcore.${local.region}.amazonaws.com" }
  key_context         = { "kms:EncryptionContext:aws:bedrock-agentcore-gateway:arn" = local.gateway_arn_pattern }

  role_statements = concat(
    [
      {
        Sid      = "ReadPolicyEngine"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:GetPolicyEngine"]
        Resource = ["${local.agentcore_prefix}:policy-engine/${local.policy_engine_prefix}_*"]
      },
      {
        Sid      = "CheckPolicies"
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:AuthorizeAction", "bedrock-agentcore:PartiallyAuthorizeActions"]
        Resource = ["${local.agentcore_prefix}:policy-engine/${local.policy_engine_prefix}_*", local.gateway_arn_pattern]
      },
    ],
    [for statement in [
      {
        Sid       = "DescribeKey"
        Effect    = "Allow"
        Action    = ["kms:DescribeKey"]
        Resource  = [var.kms_key_arn]
        Condition = { StringEquals = local.via_agentcore }
      },
      {
        Sid      = "UseKey"
        Effect   = "Allow"
        Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource = [var.kms_key_arn]
        Condition = {
          StringEquals = { "kms:EncryptionContext:accountId" = local.account_id }
          StringLike   = { "kms:EncryptionContext:gatewayId" = "${local.gateway_name}-*" }
        }
      },
      {
        Sid       = "UseKeyForTargets"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = [var.kms_key_arn]
        Condition = { StringLike = local.key_context }
      },
      {
        Sid       = "UsePolicyKey"
        Effect    = "Allow"
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = [var.kms_key_arn]
        Condition = { StringLike = { "kms:EncryptionContext:aws:bedrock-agentcore-policy:policy-engine-arn" = "${local.agentcore_prefix}:policy-engine/${local.policy_engine_prefix}_*" } }
      },
      {
        Sid      = "GrantKey"
        Effect   = "Allow"
        Action   = ["kms:CreateGrant"]
        Resource = [var.kms_key_arn]
        Condition = {
          StringEquals                = merge(local.via_agentcore, { "kms:GrantConstraintType" = "EncryptionContextSubset" })
          StringLike                  = local.key_context
          "ForAllValues:StringEquals" = { "kms:GrantOperations" = ["Decrypt", "GenerateDataKey"] }
        }
      },
    ] : statement if var.encryption == "customer_key"],
    [for resources in [local.function_arns] : { Sid = "CallFunctions", Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = resources } if length(resources) > 0],
    [for resources in [local.api_arns] : { Sid = "CallApis", Effect = "Allow", Action = ["execute-api:Invoke"], Resource = resources } if length(resources) > 0],
    [for resources in [local.runtime_arns.role] : { Sid = "CallRuntimes", Effect = "Allow", Action = ["bedrock-agentcore:InvokeAgentRuntime"], Resource = resources } if length(resources) > 0],
    [for kind, server in local.signed_servers : { Sid = "CallSigned${kind}", Effect = "Allow", Action = server.actions, Resource = server.resources } if length(server.resources) > 0],
    [for label, target in local.role_targets : { Sid = "CallService${replace(title(replace(label, "-", " ")), " ", "")}", Effect = "Allow", Action = sort(target.smithy.actions), Resource = target.smithy.resources } if try(length(target.smithy.actions) > 0, false)],
    [for resources in [local.knowledge_base_arns] : { Sid = "SearchKnowledgeBases", Effect = "Allow", Action = ["bedrock:GetKnowledgeBase", "bedrock:Retrieve"], Resource = resources } if length(resources) > 0],
    [for resources in [["*"]] : { Sid = "SearchKnowledgeBasesInSteps", Effect = "Allow", Action = ["bedrock:AgenticRetrieveStream"], Resource = resources } if anytrue([for target in values(var.targets) : try(target.knowledge_base.agentic != null, false)])],
    [for statement in [
      { Sid = "SearchWeb", Effect = "Allow", Action = ["bedrock-agentcore:InvokeWebSearch"], Resource = ["arn:${local.partition}:bedrock-agentcore:${local.region}:aws:tool/web-search.v1"] },
      { Sid = "SearchWebThroughGateway", Effect = "Allow", Action = ["bedrock-agentcore:InvokeGateway"], Resource = [local.gateway_arn_pattern] },
    ] : statement if anytrue([for target in values(var.targets) : target.web_search != null])],
    [for statement in [{ Sid = "GetToken", Effect = "Allow", Action = ["bedrock-agentcore:GetWorkloadAccessToken"], Resource = local.workload_identities }] : statement if length(local.logins) > 0],
    [for logins in [local.api_keys] : { Sid = "UseApiKeys", Effect = "Allow", Action = ["bedrock-agentcore:GetResourceApiKey"], Resource = concat(local.workload_identities, ["${local.agentcore_prefix}:token-vault/default"], logins[*].arn) } if length(logins) > 0],
    [for logins in [local.oauth] : { Sid = "UseOauthClients", Effect = "Allow", Action = ["bedrock-agentcore:GetResourceOauth2Token"], Resource = concat(local.workload_identities, ["${local.agentcore_prefix}:token-vault/default"], logins[*].arn) } if length(logins) > 0],
    [for audiences in [local.signed_token_uses] : merge(
      { Sid = "GetSignedToken", Effect = "Allow", Action = ["sts:GetWebIdentityToken"], Resource = ["*"] },
      { for name, uses in { Condition = audiences } : name => { "ForAllValues:StringEquals" = { "sts:IdentityTokenAudience" = uses }, Null = { "sts:IdentityTokenAudience" = "false" } } if !contains(uses, "*") },
    ) if length(audiences) > 0],
    [for logins in [local.logins] : { Sid = "ReadSecrets", Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = distinct(logins[*].secret.secret_arn) } if length(logins) > 0],
    [for keys in [distinct([for login in local.logins : login.secret.kms_key_arn if login.secret.kms_key_arn != null])] : { Sid = "DecryptSecrets", Effect = "Allow", Action = ["kms:Decrypt"], Resource = keys, Condition = { StringEquals = { "kms:ViaService" = "secretsmanager.${local.region}.amazonaws.com" } } } if length(keys) > 0],
    [for files in [local.s3_files] : { Sid = "ReadSchemas", Effect = "Allow", Action = ["s3:GetObject"], Resource = distinct([for file in files : "arn:${local.partition}:s3:::${trimprefix(file.uri, "s3://")}"]) } if length(files) > 0],
    [for keys in [distinct([for file in local.s3_files : file.kms_key_arn if file.kms_key_arn != null])] : { Sid = "DecryptSchemas", Effect = "Allow", Action = ["kms:Decrypt"], Resource = keys, Condition = { StringLike = { "kms:ViaService" = "s3.*.amazonaws.com" } } } if length(keys) > 0],
  )

  invoke_policy_json = var.authorizer == "jwt" ? null : jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [{ Sid = "CallGateway", Effect = "Allow", Action = ["bedrock-agentcore:InvokeGateway"], Resource = [aws_bedrockagentcore_gateway.this.gateway_arn] }],
      [for resources in [local.runtime_arns.caller] : { Sid = "CallRuntimes", Effect = "Allow", Action = ["bedrock-agentcore:InvokeAgentRuntime"], Resource = resources } if length(resources) > 0],
    )
  })

  export_name = length(local.rendered_name) <= 48 ? var.name : substr(md5(local.rendered_name), 0, 8)
  log_types   = merge({ for label, type in { agw-log = "APPLICATION_LOGS" } : label => type if var.logs.create }, { for label, type in { agw-trace = "TRACES" } : label => type if var.traces })

  alarm_rules = {
    system_errors = {
      select  = "SUM(SystemErrors)"
      default = 0
      text    = "requests failed inside AWS or at a target in 5 minutes. Look at the log and the traces, and at the function or server behind the tool."
    }
    throttled = {
      select  = "SUM(Throttles)"
      default = 0
      text    = "requests in 5 minutes were over a limit. Check rate_limits, and the quotas of AgentCore."
    }
    user_errors = {
      select  = "SUM(UserErrors)"
      default = null
      text    = "requests in 5 minutes were refused as wrong or not allowed. Check the role or token of the caller and the arguments of the tools."
    }
    latency = {
      select  = "AVG(Latency)"
      default = null
      text    = "milliseconds until an answer starts. Compare it with the metric TargetExecutionTime to see if a target is slow."
    }
    denied = {
      select  = "SUM(DenyDecisions)"
      default = null
      text    = "calls in 5 minutes that no policy permits. In LOG_ONLY they still went through. Look at the traces, then change the policy or the agent."
    }
  }

  thresholds = merge({ for key, alarm in local.alarm_rules : key => alarm.default if alarm.default != null }, var.alarms.thresholds)

  alarms = { for key, threshold in local.thresholds : key => {
    description         = "AgentCore gateway ${local.gateway_name}: more than ${threshold} ${local.alarm_rules[key].text}"
    comparison_operator = "GreaterThanThreshold"
    threshold           = threshold
    evaluation_periods  = key == "latency" ? 3 : 1
    datapoints_to_alarm = key == "latency" ? 3 : 1
    treat_missing_data  = "notBreaching"

    metric_queries = {
      requests = {
        expression  = key == "denied" ? "SELECT ${local.alarm_rules[key].select} FROM \"AWS/Bedrock-AgentCore\" WHERE PolicyEngine = '${aws_bedrockagentcore_policy_engine.this["this"].policy_engine_id}' AND OperationName = 'AuthorizeAction'" : "SELECT ${local.alarm_rules[key].select} FROM \"AWS/Bedrock-AgentCore\" WHERE Resource = '${aws_bedrockagentcore_gateway.this.gateway_arn}'"
        period      = 300
        return_data = true
      }
    }
  } if var.alarms.create && !contains(var.alarms.disabled, key) }
}
