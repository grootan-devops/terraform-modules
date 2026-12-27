locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  agent_name    = coalesce(var.agent_name, replace(local.rendered_name, "-", "_"))
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id
  agentcore_arn = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account_id}"
  is_harness    = var.type == "harness"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  makes_memory  = var.memory == null ? false : var.memory.existing == null
  makes_browser = var.browser == null ? false : var.browser.recording != null || var.browser.signing || var.browser.in_vpc
  makes_sandbox = var.code_interpreter == null ? false : var.code_interpreter.internet || var.code_interpreter.in_vpc || var.code_interpreter.role != null
  evaluators    = var.evaluation == null ? {} : var.evaluation.evaluators
  online        = var.evaluation == null ? null : var.evaluation.online
  recording     = var.browser == null ? null : var.browser.recording
  skills        = var.skills == null ? { aws = [], s3 = {}, git = {}, paths = [] } : var.skills
  model_key     = var.model == null ? null : var.model.api_key
  aws_browser   = var.browser == null ? false : !local.makes_browser && var.browser.existing == null
  aws_sandbox   = var.code_interpreter == null ? false : !local.makes_sandbox && var.code_interpreter.existing == null
  stores_data   = local.makes_memory || length(local.evaluators) > 0 || var.gateway != null || var.logs.create

  role_arn         = var.role == null ? module.role[0].arn : var.role.arn
  memory_arn       = var.memory == null ? null : local.makes_memory ? aws_bedrockagentcore_memory.this[0].arn : var.memory.existing.arn
  gateway_arn      = one(module.gateway[*].arn)
  browser_arn      = var.browser == null ? null : local.makes_browser ? aws_bedrockagentcore_browser.this[0].browser_arn : var.browser.existing == null ? "arn:${local.partition}:bedrock-agentcore:${local.region}:aws:browser/aws.browser.v1" : var.browser.existing.arn
  sandbox_arn      = var.code_interpreter == null ? null : local.makes_sandbox ? aws_bedrockagentcore_code_interpreter.this[0].code_interpreter_arn : var.code_interpreter.existing == null ? "arn:${local.partition}:bedrock-agentcore:${local.region}:aws:code-interpreter/aws.codeinterpreter.v1" : var.code_interpreter.existing.arn
  aws_tool_arn     = "arn:${local.partition}:bedrock-agentcore:${local.region}:aws:"
  agent_id         = local.is_harness ? aws_bedrockagentcore_harness.this[0].harness_id : aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id
  agent_arn        = local.is_harness ? aws_bedrockagentcore_harness.this[0].arn : aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_arn
  harness_runtime  = try(aws_bedrockagentcore_harness.this[0].environment_actual[0].agentcore_runtime_environment[0], null)
  runtime_arn      = local.is_harness ? try(coalesce(local.harness_runtime.agent_runtime_arn), null) : aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_arn
  runtime_id       = local.is_harness ? try(coalesce(local.harness_runtime.agent_runtime_id), "harness_${local.agent_name}") : aws_bedrockagentcore_agent_runtime.this[0].agent_runtime_id
  runtime_name     = local.is_harness ? try(coalesce(local.harness_runtime.agent_runtime_name), "harness_${local.agent_name}") : local.agent_name
  endpoint_segment = local.is_harness ? "harness-endpoint" : "runtime-endpoint"

  endpoint_arns = merge(
    { DEFAULT = "${local.agent_arn}/${local.endpoint_segment}/DEFAULT" },
    { for name in keys(aws_cloudcontrolapi_resource.endpoint) : name => "${local.agent_arn}/${local.endpoint_segment}/${name}" },
    { for name, endpoint in aws_bedrockagentcore_agent_runtime_endpoint.this : name => endpoint.agent_runtime_endpoint_arn },
  )

  used_models = merge(
    var.model == null ? {} : { agent = { id = trimprefix(var.model.id, "bedrock/"), invoke_arns = var.model.invoke_arns } },
    !local.memory_prompts ? {} : { memory = var.memory.model },
    { for label, evaluator in local.evaluators : "evaluator_${label}" => evaluator.model if evaluator.model != null },
  )

  model_arns = {
    for user, model in local.used_models : user => length(model.invoke_arns) > 0 ? model.invoke_arns : can(regex("^(global|apac|us-gov|[a-z]{2})\\.", model.id)) ? [
      "arn:${local.partition}:bedrock:${local.region}:${local.account_id}:inference-profile/${model.id}",
      "arn:${local.partition}:bedrock:*::foundation-model/${replace(model.id, "/^(global|apac|us-gov|[a-z]{2})\\./", "")}",
    ] : ["arn:${local.partition}:bedrock:${local.region}::foundation-model/${model.id}"]
  }

  api_keys = merge(var.api_keys, local.model_key == null ? {} : { model = local.model_key })

  invoke_actions = local.is_harness ? ["bedrock-agentcore:InvokeHarness", "bedrock-agentcore:InvokeAgentRuntime"] : concat(
    ["bedrock-agentcore:InvokeAgentRuntime"], var.runtime.protocol == "a2a" ? ["bedrock-agentcore:GetAgentCard"] : [],
  )

  restricted_headers = [
    "accept", "accept-ch", "accept-ch-lifetime", "accept-charset", "accept-encoding", "accept-language", "accept-ranges",
    "access-control-allow-credentials", "access-control-allow-headers", "access-control-allow-methods", "access-control-allow-origin",
    "access-control-expose-headers", "access-control-max-age", "access-control-request-headers", "access-control-request-method", "cache-control",
    "cf-connecting-ip", "cf-ray", "clear-site-data", "connection", "content-encoding", "content-language", "content-length", "content-location",
    "content-range", "content-security-policy", "content-security-policy-report-only", "content-type", "cookie", "cross-origin-embedder-policy",
    "cross-origin-opener-policy", "cross-origin-resource-policy", "date", "downlink", "dpr", "ect", "etag", "expect-ct", "expires", "feature-policy",
    "forwarded", "from", "host", "if-match", "if-modified-since", "if-none-match", "if-range", "if-unmodified-since", "keep-alive", "last-modified",
    "link", "location", "origin", "permissions-policy", "pragma", "proxy-authorization", "proxy-connection", "public-key-pins",
    "public-key-pins-report-only", "range", "referer", "referrer-policy", "retry-after", "rtt", "save-data", "sec-websocket-accept",
    "sec-websocket-extensions", "sec-websocket-key", "sec-websocket-protocol", "sec-websocket-version", "server", "set-cookie",
    "strict-transport-security", "te", "trailer", "transfer-encoding", "true-client-ip", "upgrade", "user-agent", "vary", "via", "viewport-width", "width",
    "www-authenticate", "x-cache", "x-client-ip", "x-cluster-client-ip", "x-content-type-options", "x-csrf-token", "x-forwarded-for", "x-forwarded-host",
    "x-forwarded-proto", "x-frame-options", "x-original-host", "x-original-url", "x-originating-ip", "x-real-ip", "x-requested-with", "x-rewrite-url",
    "x-served-by", "x-source-ip", "x-xss-protection",
  ]

  invoke_policy_json = var.jwt != null ? null : jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "CallTheAgent"
      Effect   = "Allow"
      Action   = local.invoke_actions
      Resource = concat([local.agent_arn], values(local.endpoint_arns))
    }]
  })

  log_types = concat(local.is_harness ? [] : ["application", "usage"], local.makes_memory ? ["memory"] : [])

  metric_alarms = merge(
    {
      system_errors = { metric = "SystemErrors", stat = "SUM", default = 1, text = "calls in 5 minutes failed inside AgentCore. Look at the log group of the agent and at the AWS Health Dashboard." }
      throttles     = { metric = "Throttles", stat = "SUM", default = 1, text = "calls in 5 minutes were refused, because there were too many. Compare them with the quotas of AgentCore and ask for more." }
      user_errors   = { metric = "UserErrors", stat = "SUM", default = null, text = "calls in 5 minutes were wrong or failed in the agent. Look at the rights of the caller and at the log group of the agent." }
      invocations   = { metric = "Invocations", stat = "SUM", default = null, text = "calls in 5 minutes. Each one costs money: look for an app that calls the agent in a loop." }
      latency       = { metric = "Latency", stat = "AVG", default = null, text = "milliseconds for a whole answer on average. Look at the traces for a slow tool or model." }
    },
    local.makes_memory ? {
      memory_errors = { metric = "Errors", stat = "SUM", default = 1, text = "requests to the memory failed in 5 minutes. Look at the log of the memory, the key and the role." }
    } : {},
  )

  alarms = {
    for key, alarm in local.metric_alarms : key => {
      description         = "Agent ${local.agent_name}: ${lookup(var.alarms.thresholds, key, alarm.default)} or more ${alarm.text}"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.default)
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"

      metric_queries = {
        query = {
          expression  = "SELECT ${alarm.stat}(${alarm.metric}) FROM \"AWS/Bedrock-AgentCore\" WHERE Resource = '${key == "memory_errors" ? local.memory_arn : local.runtime_arn == null ? local.agent_arn : local.runtime_arn}'"
          period      = 300
          return_data = true
        }
      }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (alarm.default != null || contains(keys(var.alarms.thresholds), key))
  }
}
