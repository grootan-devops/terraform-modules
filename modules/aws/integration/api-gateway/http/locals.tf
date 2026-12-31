locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  is_http                    = var.protocol == "HTTP"
  stage_name                 = coalesce(var.stage_name, local.is_http ? "$default" : "live")
  route_selection_expression = local.is_http ? "$request.method $request.path" : coalesce(var.route_selection_expression, "$request.body.action")
  max_timeout_seconds        = local.is_http ? 30 : 29
  creates_domain             = try(var.domain.create, false)
  default_endpoint_disabled  = var.domain == null ? false : !var.domain.keep_default_endpoint
  has_logs                   = var.access_logs.create || var.execution_logs.create
  execution_log_level        = local.is_http ? null : var.execution_logs.create ? var.execution_logs.level : "OFF"
  execution_log_messages     = var.execution_logs.create && var.execution_logs.full_messages
}

locals {
  smaller_limit_regions = [
    "af-south-1", "ap-south-2", "ap-southeast-3", "ap-southeast-4", "ap-southeast-5", "ap-southeast-7", "ca-west-1",
    "eu-central-2", "eu-south-1", "eu-south-2", "il-central-1", "me-central-1", "mx-central-1",
  ]
  account_limit = contains(local.smaller_limit_regions, data.aws_region.current.region) ? { rate = 2500, burst = 1250 } : { rate = 10000, burst = 5000 }
  throttling    = var.throttling == null ? local.account_limit : var.throttling
}

locals {
  http_service_actions = {
    "events:PutEvents"          = { subtype = "EventBridge-PutEvents", required = ["Detail", "DetailType", "Source"], optional = ["Resources", "Time", "TraceHeader"] }
    "kinesis:PutRecord"         = { subtype = "Kinesis-PutRecord", required = ["Data", "PartitionKey"], optional = ["ExplicitHashKey", "SequenceNumberForOrdering"] }
    "sqs:DeleteMessage"         = { subtype = "SQS-DeleteMessage", required = ["ReceiptHandle"], optional = [] }
    "sqs:PurgeQueue"            = { subtype = "SQS-PurgeQueue", required = [], optional = [] }
    "sqs:ReceiveMessage"        = { subtype = "SQS-ReceiveMessage", required = [], optional = ["AttributeNames", "MaxNumberOfMessages", "MessageAttributeNames", "ReceiveRequestAttemptId", "VisibilityTimeout", "WaitTimeSeconds"] }
    "sqs:SendMessage"           = { subtype = "SQS-SendMessage", required = ["MessageBody"], optional = ["DelaySeconds", "MessageAttributes", "MessageDeduplicationId", "MessageGroupId", "MessageSystemAttributes"] }
    "states:StartExecution"     = { subtype = "StepFunctions-StartExecution", required = [], optional = ["Input", "Name"] }
    "states:StartSyncExecution" = { subtype = "StepFunctions-StartSyncExecution", required = [], optional = ["Input", "Name", "TraceHeader"] }
    "states:StopExecution"      = { subtype = "StepFunctions-StopExecution", required = ["ExecutionArn"], optional = ["Cause", "Error"] }
  }

  service_routes     = { for key, route in var.routes : key => route.aws_service if route.aws_service != null }
  has_service_routes = length(local.service_routes) > 0
  service_role_arn   = var.role == null ? one(module.service_role[*].arn) : var.role.arn

  service_arn_parts = { for key, service in local.service_routes : key => split(":", service.arn) }

  service_target_parameters = {
    for key, service in local.service_routes : key => merge(
      { Region = local.service_arn_parts[key][3] },
      split(":", service.action)[0] == "events" ? { EventBusName = service.arn } : {},
      split(":", service.action)[0] == "kinesis" ? { StreamName = trimprefix(local.service_arn_parts[key][5], "stream/") } : {},
      split(":", service.action)[0] == "sqs" ? { QueueUrl = "https://sqs.${local.service_arn_parts[key][3]}.${data.aws_partition.current.dns_suffix}/${local.service_arn_parts[key][4]}/${local.service_arn_parts[key][5]}" } : {},
      startswith(service.action, "states:Start") ? { StateMachineArn = service.arn } : {},
    )
  }

  service_policy_json = jsonencode({
    Version = "2012-10-17"
    Statement = concat(
      [
        for action in distinct(values(local.service_routes)[*].action) : {
          Sid    = replace(action, ":", "")
          Effect = "Allow"
          Action = [action]
          Resource = distinct([
            for key, service in local.service_routes : action == "states:StopExecution" ? "${replace(join(":", slice(local.service_arn_parts[key], 0, 7)), ":stateMachine:", ":execution:")}:*" : service.arn
            if service.action == action
          ])
        }
      ],
      [
        for services in [[for service in values(local.service_routes) : service if service.kms_key_arn != null]] : {
          Sid      = "UseKeys"
          Effect   = "Allow"
          Action   = ["kms:Decrypt", "kms:GenerateDataKey"]
          Resource = distinct(services[*].kms_key_arn)
          Condition = {
            StringLike = { "kms:ViaService" = distinct([for service in services : "${split(":", service.action)[0]}.*.${data.aws_partition.current.dns_suffix}"]) }
          }
        } if length(services) > 0
      ],
    )
  })
}

locals {
  authorization_types = {
    for key, route in var.routes : key => (
      route.authorizer == null || route.authorizer == "none" ? "NONE" :
      route.authorizer == "iam" ? "AWS_IAM" :
      var.authorizers[route.authorizer].jwt != null ? "JWT" : "CUSTOM"
    )
  }

  authorizer_uris = {
    for key, authorizer in var.authorizers : key => "arn:${data.aws_partition.current.partition}:apigateway:${split(":", authorizer.lambda.arn)[3]}:lambda:path/2015-03-31/functions/${authorizer.lambda.arn}/invocations"
    if authorizer.lambda != null
  }

  identity_sources = {
    for key, authorizer in var.authorizers : key => [
      for source in authorizer.jwt != null ? authorizer.jwt.sources : authorizer.lambda.sources :
      "${local.is_http ? "$" : ""}${startswith(source, "context.") ? "" : local.is_http ? "request." : "route.request."}${source}"
    ]
  }

  integrations = {
    for key, route in var.routes : key => {
      type = (
        route.lambda != null ? "AWS_PROXY" :
        route.aws_service != null ? (local.is_http ? "AWS_PROXY" : "AWS") :
        route.mock ? "MOCK" : "HTTP_PROXY"
      )
      subtype = local.is_http && route.aws_service != null ? local.http_service_actions[route.aws_service.action].subtype : null
      uri = (
        route.lambda != null ? "arn:${data.aws_partition.current.partition}:apigateway:${split(":", route.lambda.arn)[3]}:lambda:path/2015-03-31/functions/${route.lambda.arn}/invocations" :
        route.private != null ? route.private.arn :
        route.aws_service != null && !local.is_http ? "arn:${data.aws_partition.current.partition}:apigateway:${local.service_arn_parts[key][3]}:${split(":", route.aws_service.action)[0]}:action/${split(":", route.aws_service.action)[1]}" :
        route.url
      )
      method = (
        route.mock || local.is_http && route.aws_service != null ? null :
        route.lambda != null || route.aws_service != null ? "POST" :
        coalesce(route.method, local.is_http ? "ANY" : "POST")
      )
      template = route.mock ? jsonencode({ statusCode = 200 }) : try(route.aws_service.body_template, null)
      request_parameters = local.is_http && route.aws_service != null ? merge(
        route.aws_service.parameters,
        local.service_target_parameters[key],
      ) : route.request_parameters
    }
  }

  vpc_link_ids = {
    for key, link in var.vpc_links : key => link.existing == null ? aws_apigatewayv2_vpc_link.this[key].id : link.existing.id
  }

  lambda_permissions = merge(
    {
      for key, route in var.routes : "route ${key}" => {
        function_arn = route.lambda.arn
        source_arn   = "${aws_apigatewayv2_api.this.execution_arn}/*/${local.is_http && key != "$default" ? "*${split(" ", key)[1]}" : key}"
      } if route.lambda != null && try(route.lambda.create_permission, false)
    },
    {
      for key, authorizer in var.authorizers : "authorizer ${key}" => {
        function_arn = authorizer.lambda.arn
        source_arn   = "${aws_apigatewayv2_api.this.execution_arn}/authorizers/${aws_apigatewayv2_authorizer.this[key].id}"
      } if authorizer.lambda != null && try(authorizer.lambda.create_permission, false)
    },
  )
}

locals {
  public_url = var.domain == null ? trimsuffix(aws_apigatewayv2_stage.this.invoke_url, "/") : join("/", compact(["${local.is_http ? "https" : "wss"}://${var.domain.name}", var.domain.base_path]))

  http_log_fields = {
    httpMethod              = "$context.httpMethod"
    protocol                = "$context.protocol"
    responseLength          = "$context.responseLength"
    responseLatency         = "$context.responseLatency"
    integrationErrorMessage = "$context.integrationErrorMessage"
  }

  websocket_log_fields = {
    eventType        = "$context.eventType"
    connectionId     = "$context.connectionId"
    integrationError = "$context.integration.error"
  }

  access_log_format = jsonencode(merge(
    {
      requestId         = "$context.requestId"
      extendedRequestId = "$context.extendedRequestId"
      ip                = "$context.identity.sourceIp"
      requestTime       = "$context.requestTime"
      routeKey          = "$context.routeKey"
      stage             = "$context.stage"
      status            = "$context.status"
      authorizerError   = "$context.authorizer.error"
    },
    { for key, value in merge(local.http_log_fields, local.websocket_log_fields) : key => value if contains(keys(local.is_http ? local.http_log_fields : local.websocket_log_fields), key) },
  ))
}

locals {
  alarm_catalog = {
    HTTP = {
      server_errors = { metric = "5xx", threshold = 5, description = "The API returned errors of the server. Look in the access logs for the route, then at the function or backend behind it." }
      client_errors = { metric = "4xx", threshold = null, description = "The API refused many requests. Look in the access logs for 401 and 403 (sign-in), 404 (route) and 429 (throttling)." }
      latency       = { metric = "Latency", threshold = 5000, description = "The slowest 1 percent of the answers take too long. Look at the function or backend behind the API." }
      requests      = { metric = "Count", threshold = null, description = "The API gets more requests than normal. Look in the access logs who sends them, and lower the throttling." }
    }

    WEBSOCKET = {
      integration_errors = { metric = "IntegrationError", threshold = 5, description = "The function or backend behind the API returned errors. Look at its logs." }
      execution_errors   = { metric = "ExecutionError", threshold = 1, description = "The API could not call the function or backend. Look at the permission of the function, the role and the execution logs." }
      backend_latency    = { metric = "IntegrationLatency", threshold = 5000, description = "The slowest 1 percent of the calls to the backend take too long. Look at the function or backend behind the API." }
      client_errors      = { metric = "ClientError", threshold = null, description = "The API refused many messages. Look in the access logs for sign-in errors, throttling and wrong messages." }
      connections        = { metric = "ConnectCount", threshold = null, description = "More clients connect than normal. Look in the access logs who they are." }
      messages           = { metric = "MessageCount", threshold = null, description = "The API sends or gets more messages than normal, and each one costs money. Look in the access logs who sends them." }
    }
  }[var.protocol]

  alarms = {
    for key, alarm in local.alarm_catalog : key => {
      description         = "${alarm.description} API ${local.rendered_name}."
      namespace           = "AWS/ApiGateway"
      metric_name         = alarm.metric
      statistic           = endswith(alarm.metric, "Latency") ? null : "Sum"
      extended_statistic  = endswith(alarm.metric, "Latency") ? "p99" : null
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = lookup(var.alarms.thresholds, key, alarm.threshold)
      period              = 300
      evaluation_periods  = 1
      treat_missing_data  = "notBreaching"
      dimensions          = { ApiId = aws_apigatewayv2_api.this.id, Stage = local.stage_name }
    } if var.alarms.create && !contains(var.alarms.disabled, key) && (contains(keys(var.alarms.thresholds), key) || alarm.threshold != null)
  }
}
