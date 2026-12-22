locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  # Harness names have at most 40 characters. Longer names keep a 34-character prefix (trailing hyphens
  # stripped), then "-" and a 5-character MD5 of the full name.
  id = length(local.rendered_name) > 40 ? "${replace(substr(local.rendered_name, 0, 34), "/-+$/", "")}-${substr(md5(local.rendered_name), 0, 5)}" : local.rendered_name

  # AWS allows letters, digits and underscores only.
  harness_name = replace(local.id, "-", "_")

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  partition = data.aws_partition.current.partition
  region    = data.aws_region.current.region
  account   = data.aws_caller_identity.current.account_id

  agentcore_arn = "arn:${local.partition}:bedrock-agentcore:${local.region}:${local.account}"

  api_format = var.model.provider == "bedrock" ? coalesce(var.model.api_format, "converse_stream") : var.model.api_format

  # The harness has no guardrail argument: the guardrail travels in the Converse request parameters.
  guardrail_params = var.guardrail == null ? {} : {
    guardrailConfig = {
      guardrailIdentifier = var.guardrail.arn
      guardrailVersion    = var.guardrail.version
      trace               = var.guardrail.trace
    }
  }

  additional_params = var.guardrail == null ? var.model.additional_params : jsonencode(merge(try(jsondecode(var.model.additional_params), {}), local.guardrail_params))

  # The tool name; allowed_tools selects it as @gateway.
  gateway_tool_name = "gateway"

  allowed_tools = distinct(concat(
    var.allowed_tools,
    var.gateway.create && !contains(var.allowed_tools, "*") && !anytrue([for tool in var.allowed_tools : startswith(tool, "@${local.gateway_tool_name}")]) ? ["@${local.gateway_tool_name}"] : [],
  ))

  gateway = one(values(aws_bedrockagentcore_gateway.this))

  runtime_arn = try(aws_bedrockagentcore_harness.this.environment_actual[0].agentcore_runtime_environment[0].agent_runtime_arn, null)

  memory_arn = {
    managed  = try(aws_bedrockagentcore_harness.this.memory_actual[0].managed_memory_configuration[0].arn, null)
    existing = var.memory.arn
    disabled = null
  }[var.memory.mode]

  # A null threshold means the alarm exists only when the caller sets alarms.thresholds for it.
  alarm_catalogue = {
    system_errors = {
      metric_name = "SystemErrors"
      statistic   = "Sum"
      threshold   = 5
      description = "The gateway returned server errors. Check the target functions and knowledge bases, then the AWS Health Dashboard."
    }
    throttles = {
      metric_name = "Throttles"
      statistic   = "Sum"
      threshold   = 1
      description = "The gateway throttled requests. Compare the request rate with the AgentCore gateway quotas and request an increase."
    }
    user_errors = {
      metric_name = "UserErrors"
      statistic   = "Sum"
      threshold   = null
      description = "The gateway rejected requests as invalid. Check tool schemas, and the permissions of the agent role and the gateway role."
    }
    latency = {
      metric_name = "Latency"
      statistic   = "Average"
      threshold   = null
      description = "Gateway latency (milliseconds) is high. Compare it with TargetExecutionTime to see whether a target is slow."
    }
  }

  alarm_thresholds = { for key, alarm in local.alarm_catalogue : key => lookup(var.alarms.thresholds, key, alarm.threshold) }

  alarms = {
    for key, alarm in local.alarm_catalogue : key => {
      description         = "${alarm.description} Gateway ${local.id}."
      namespace           = "AWS/Bedrock-AgentCore"
      metric_name         = alarm.metric_name
      dimensions          = { Resource = local.gateway.gateway_arn }
      statistic           = alarm.statistic
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = local.alarm_thresholds[key]
      period              = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      treat_missing_data  = "notBreaching"
    } if var.alarms.create && var.gateway.create && local.alarm_thresholds[key] != null && !contains(var.alarms.disabled, key)
  }
}
