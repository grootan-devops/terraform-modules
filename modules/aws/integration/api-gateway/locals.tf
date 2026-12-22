locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  is_websocket = var.api.protocol_type == "WEBSOCKET"

  # Integration kind, decided by which target object is set. The target values may be unknown at plan
  # (a function created in the same apply); whether an object is null is always known.
  integration_kinds = {
    for key, integration in var.integrations : key => (
      integration.lambda != null ? "lambda" :
      integration.http != null ? "url" :
      integration.load_balancer != null || integration.cloud_map != null ? "private" :
      integration.aws_service != null ? "aws_service" : "mock"
    )
  }

  integration_settings = {
    for key, integration in var.integrations : key => {
      type = (
        local.integration_kinds[key] == "mock" ? "MOCK" :
        local.integration_kinds[key] == "lambda" ? coalesce(try(integration.websocket.type, null), "AWS_PROXY") :
        local.integration_kinds[key] == "aws_service" ? "AWS_PROXY" :
        coalesce(try(integration.websocket.type, null), "HTTP_PROXY")
      )
      uri = (
        integration.lambda != null ? integration.lambda.invoke_arn :
        integration.http != null ? integration.http.url :
        integration.load_balancer != null ? integration.load_balancer.listener_arn :
        integration.cloud_map != null ? integration.cloud_map.service_arn : null
      )
      method = integration.method != null ? integration.method : (
        local.integration_kinds[key] == "lambda" ? "POST" :
        contains(["url", "private"], local.integration_kinds[key]) ? (local.is_websocket ? "POST" : "ANY") : null
      )
      payload_format_version = local.is_websocket ? null : coalesce(integration.payload_format_version, local.integration_kinds[key] == "lambda" ? "2.0" : "1.0")
      credentials_arn        = integration.aws_service != null ? integration.aws_service.credentials_arn : try(integration.websocket.credentials_arn, null)
      # ARNs that must be in the caller's account: the function, listener or Cloud Map service, and the credentials role.
      owned_arns = [
        for arn in [
          integration.lambda != null ? regex("functions/(arn:[^/]+)/invocations$", integration.lambda.invoke_arn)[0] : null,
          try(integration.load_balancer.listener_arn, null),
          try(integration.cloud_map.service_arn, null),
          integration.aws_service != null ? integration.aws_service.credentials_arn : try(integration.websocket.credentials_arn, null),
        ] : arn if arn != null
      ]
    }
  }

  # Unqualified function ARN and qualifier (alias or version) of each Lambda integration and authorizer.
  # The keys depend only on which objects are set, so for_each works with unknown invoke ARNs.
  lambda_functions = merge(
    {
      for key, integration in var.integrations : "integration-${key}" => regex("functions/(arn:[^/]+)/invocations$", integration.lambda.invoke_arn)[0]
      if integration.lambda != null
    },
    {
      for key, authorizer in var.authorizers : "authorizer-${key}" => regex("functions/(arn:[^/]+)/invocations$", authorizer.lambda.invoke_arn)[0]
      if authorizer.lambda != null
    },
  )

  # Module stage defaults (not AWS defaults), the one source for explicit stages and the implicit
  # $default stage. The stages variable leaves these attributes null so they are filled here.
  stage_defaults = {
    throttling               = { rate_limit = 100, burst_limit = 200 }
    detailed_metrics_enabled = false
  }

  # An empty stages map on HTTP means one $default stage; variables.tf rejects an empty map on WEBSOCKET.
  # The implicit stage sets only its name; every other attribute is null or empty, as the variable's
  # optional() defaults give, and goes through the same merge as an explicit stage.
  stages = {
    for key, stage in length(var.stages) > 0 ? var.stages : {
      default = {
        name                     = "$default"
        description              = null
        auto_deploy              = null
        variables                = {}
        throttling               = { rate_limit = null, burst_limit = null }
        detailed_metrics_enabled = null
        route_settings           = {}
        websocket                = null
      }
      } : key => merge(stage, {
        name        = coalesce(stage.name, key)
        auto_deploy = coalesce(stage.auto_deploy, !local.is_websocket)
        throttling = {
          rate_limit  = coalesce(stage.throttling.rate_limit, local.stage_defaults.throttling.rate_limit)
          burst_limit = coalesce(stage.throttling.burst_limit, local.stage_defaults.throttling.burst_limit)
        }
        detailed_metrics_enabled = coalesce(stage.detailed_metrics_enabled, local.stage_defaults.detailed_metrics_enabled)
    })
  }

  manual_deployment = anytrue([for stage in values(local.stages) : !stage.auto_deploy])

  # Redeploys the manual deployment whenever the API definition changes.
  deployment_hash = sha1(jsonencode({
    api          = var.api
    authorizers  = var.authorizers
    integrations = var.integrations
    routes       = var.routes
    models       = var.websocket_models
    vpc_links    = var.vpc_links
  }))

  # AWS JSON example from the HTTP API logging page plus $context.stage, so one log group serves every stage.
  # WebSocket uses only variables listed on the WebSocket logging page.
  access_log_format = coalesce(var.logging.format, local.is_websocket ? jsonencode({
    requestId         = "$context.requestId"
    extendedRequestId = "$context.extendedRequestId"
    ip                = "$context.identity.sourceIp"
    requestTime       = "$context.requestTime"
    routeKey          = "$context.routeKey"
    eventType         = "$context.eventType"
    connectionId      = "$context.connectionId"
    status            = "$context.status"
    stage             = "$context.stage"
    }) : jsonencode({
    requestId         = "$context.requestId"
    extendedRequestId = "$context.extendedRequestId"
    ip                = "$context.identity.sourceIp"
    requestTime       = "$context.requestTime"
    httpMethod        = "$context.httpMethod"
    routeKey          = "$context.routeKey"
    status            = "$context.status"
    protocol          = "$context.protocol"
    responseLength    = "$context.responseLength"
    stage             = "$context.stage"
  }))

  created_custom_domains = { for key, domain in var.custom_domains : key => domain if domain.create }

  api_mappings = merge({}, [
    for domain_key, domain in var.custom_domains : {
      for mapping_key, mapping in domain.mappings : "${domain_key}/${mapping_key}" => merge(mapping, { domain = domain_key })
    }
  ]...)

  created_vpc_links = { for key, link in var.vpc_links : key => link if link.network != null }

  vpc_link_egress_rules = merge({}, [
    for link_key, link in local.created_vpc_links : {
      for rule_key, rule in link.egress_rules : "${link_key}/${rule_key}" => merge(rule, { vpc_link = link_key })
    }
  ]...)

  vpc_link_ids = merge(
    { for key, link in var.vpc_links : key => link.existing_id if link.existing_id != null },
    { for key, link in aws_apigatewayv2_vpc_link.this : key => link.id },
  )

  route_responses = merge({}, [
    for route_key, route in var.routes : {
      for response_key, response in route.websocket.responses : "${route_key}/${response_key}" => merge(response, { route = route_key })
    } if route.websocket != null
  ]...)

  integration_responses = merge({}, [
    for integration_key, integration in var.integrations : {
      for response_key, response in integration.websocket.responses : "${integration_key}/${response_key}" => merge(response, { integration = integration_key })
    } if integration.websocket != null
  ]...)

  # Module defaults, not AWS guidance. Per-stage keys are <base>__<stage key>.
  alarm_bases = local.is_websocket ? tomap({
    ws_integration_error = {
      metric_name         = "IntegrationError"
      statistic           = "Sum"
      extended_statistic  = null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 5
      description         = "The integration returned 4XX/5XX responses. Check the integration's logs (Lambda or HTTP backend) and the access log for the failing routeKey."
    }
    ws_execution_error = {
      metric_name         = "ExecutionError"
      statistic           = "Sum"
      extended_statistic  = null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1
      description         = "API Gateway failed to call the integration. Check integration permissions (Lambda permission, credentials role), the integration timeout and the access log status for the stage."
    }
    ws_client_error = {
      metric_name         = "ClientError"
      statistic           = "Sum"
      extended_statistic  = null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 100
      description         = "API Gateway returned 4XX before invoking the integration. Check authorizer denials, throttling and malformed messages in the access log; look for a client release or an attack."
    }
    }) : tomap({
    http_5xx = {
      metric_name         = "5xx"
      statistic           = "Sum"
      extended_statistic  = null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 5
      description         = "The API returned 5XX errors. Check the access log for the failing routeKey and status, then the integration (Lambda errors, backend health, VPC link state, integration timeout)."
    }
    http_4xx = {
      metric_name         = "4xx"
      statistic           = "Sum"
      extended_statistic  = null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 100
      description         = "The API returned many 4XX errors. Check the access log for 401/403 (authorizer), 404 (route) and 429 (throttling) and whether a client release or an attack caused it."
    }
    latency_p99 = {
      metric_name         = "Latency"
      statistic           = null
      extended_statistic  = "p99"
      comparison_operator = "GreaterThanThreshold"
      threshold           = 5000
      description         = "p99 end-to-end latency is above the threshold (milliseconds). Compare with integration_latency_p99: if both are high the backend is slow; otherwise check authorizer latency."
    }
    integration_latency_p99 = {
      metric_name         = "IntegrationLatency"
      statistic           = null
      extended_statistic  = "p99"
      comparison_operator = "GreaterThanThreshold"
      threshold           = 4000
      description         = "p99 integration latency is above the threshold (milliseconds). Check the backend: Lambda duration and cold starts, load balancer target health, downstream dependencies."
    }
  })

  # The topic handed to the alarm child as the default alarm and OK action of every alarm.
  alarm_sns_topic_arn = var.alarms.sns_topic_arn

  alarm_keys = flatten([for stage_key in keys(local.stages) : [for base in keys(local.alarm_bases) : "${base}__${stage_key}"]])

  alarm_definitions = merge({}, [
    for stage_key, stage in local.stages : {
      for base, alarm in local.alarm_bases : "${base}__${stage_key}" => {
        description         = "${alarm.description} Stage ${stage.name} of API ${local.rendered_name}."
        namespace           = "AWS/ApiGateway"
        metric_name         = alarm.metric_name
        statistic           = alarm.statistic
        extended_statistic  = alarm.extended_statistic
        comparison_operator = alarm.comparison_operator
        threshold           = lookup(var.alarms.thresholds, "${base}__${stage_key}", alarm.threshold)
        period              = 300
        evaluation_periods  = 1
        treat_missing_data  = "notBreaching"
        dimensions = {
          ApiId = aws_apigatewayv2_api.this.id
          Stage = stage.name
        }
      }
    }
  ]...)
}
