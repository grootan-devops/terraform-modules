locals {
  rendered_name = "${var.application}-${var.environment}-${var.name}"
  partition     = data.aws_partition.current.partition
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id

  governance_tags = {
    Application = var.application
    Environment = var.environment
    Name        = local.rendered_name
    ManagedBy   = "Terraform"
  }

  tags = merge(var.tags, local.governance_tags)

  makes_access_log_group = var.access_logs.create && var.access_logs.firehose == null
  makes_log_group        = local.makes_access_log_group || var.execution_logs.create
  use_customer_key       = local.makes_log_group && var.encryption == "customer_key"

  is_private       = var.endpoint.type == "PRIVATE"
  makes_domain     = try(var.domain.create, false)
  has_mutual_tls   = try(var.domain.mutual_tls, null) != null
  default_endpoint = var.domain == null ? true : var.domain.keep_default_endpoint
  security_policy  = var.endpoint.security_policy != null ? var.endpoint.security_policy : var.endpoint.type == "EDGE" ? "SecurityPolicy_TLS12_PFS_2025_EDGE" : "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09"
  access_mode      = var.endpoint.strict ? "STRICT" : "BASIC"
  domain_rules     = var.domain == null ? {} : var.domain.rules
  domain_base_path = var.domain == null ? "" : var.domain.base_path == null ? "" : var.domain.base_path
  maps_base_path   = var.domain != null && (length(local.domain_rules) == 0 || try(var.domain.base_path, null) != null)

  function_uris = {
    for label, function in var.functions : label => {
      buffered = "arn:${local.partition}:apigateway:${split(":", function.arn)[3]}:lambda:path/2015-03-31/functions/${function.arn}/invocations"
      stream   = "arn:${local.partition}:apigateway:${split(":", function.arn)[3]}:lambda:path/2021-11-15/functions/${function.arn}/response-streaming-invocations"
    }
  }

  vpc_link_ids = { for label, link in var.vpc_links : label => link.existing == null ? aws_apigatewayv2_vpc_link.this[label].id : link.existing.id }

  routes = {
    for key, route in var.routes : key => merge(route, {
      method          = split(" ", key)[0]
      path            = split(" ", key)[1]
      path_parameters = [for name in regexall("\\{([A-Za-z0-9_.-]+)\\+?\\}", split(" ", key)[1]) : name[0]]
      validates_input = anytrue(values(route.parameters))
      kind            = [for kind, target in { function = route.function, http = route.http, sqs = route.sqs, step_functions = route.step_functions, event_bus = route.event_bus, aws_service = route.aws_service, mock = route.mock } : kind if target != null][0]
    })
  }

  paths = toset([for route in values(local.routes) : route.path])

  services = {
    for key, route in local.routes : key => merge(
      { headers = {}, message = "", success = {} },
      route.kind != "sqs" ? null : {
        uri     = "arn:${local.partition}:apigateway:${split(":", route.sqs.queue_arn)[3]}:sqs:path/${split(":", route.sqs.queue_arn)[4]}/${split(":", route.sqs.queue_arn)[5]}"
        method  = "POST"
        headers = { Content-Type = "'application/x-www-form-urlencoded'" }
        message = "Action=SendMessage&MessageBody=$util.urlEncode($input.body)${route.sqs.message_group_id == null ? "" : "&MessageGroupId=$util.urlEncode(\"${route.sqs.message_group_id}\")&MessageDeduplicationId=$context.requestId"}"
        success = { "2\\d{2}" = { status = 202, template = "{\"requestId\":\"$context.requestId\"}" } }
      },
      route.kind != "step_functions" ? null : {
        uri     = "arn:${local.partition}:apigateway:${split(":", route.step_functions.state_machine_arn)[3]}:states:action/${route.step_functions.wait ? "StartSyncExecution" : "StartExecution"}"
        method  = "POST"
        headers = {}
        message = "{\"stateMachineArn\":\"${route.step_functions.state_machine_arn}\",\"input\":\"$util.escapeJavaScript($input.json('$')).replaceAll(\"\\\\'\",\"'\")\"}"
        success = { "2\\d{2}" = route.step_functions.wait ? {
          status   = 200
          template = "#if($input.path('$.status') == \"SUCCEEDED\")$input.path('$.output')#else#set($context.responseOverride.status = 500){\"message\":\"Internal server error\"}#end"
          } : {
          status   = 202
          template = "{\"requestId\":\"$context.requestId\"}"
        } }
      },
      route.kind != "event_bus" ? null : {
        uri     = "arn:${local.partition}:apigateway:${split(":", route.event_bus.arn)[3]}:events:action/PutEvents"
        method  = "POST"
        headers = { X-Amz-Target = "'AWSEvents.PutEvents'", Content-Type = "'application/x-amz-json-1.1'" }
        message = "{\"Entries\":[{\"EventBusName\":\"${route.event_bus.arn}\",\"Source\":\"${route.event_bus.source}\",\"DetailType\":\"${route.event_bus.detail_type}\",\"Detail\":\"$util.escapeJavaScript($input.json('$')).replaceAll(\"\\\\'\",\"'\")\"}]}"
        success = { "2\\d{2}" = { status = 202, template = "#if($input.path('$.FailedEntryCount') == 0){\"requestId\":\"$context.requestId\"}#else#set($context.responseOverride.status = 500){\"message\":\"Internal server error\"}#end" } }
      },
      route.kind != "aws_service" ? null : {
        uri     = "arn:${local.partition}:apigateway:${local.region}:${route.aws_service.service}:${route.aws_service.action == null ? "path/${trimprefix(coalesce(route.aws_service.path, "/"), "/")}" : "action/${route.aws_service.action}"}"
        method  = route.aws_service.method
        headers = route.aws_service.headers
        message = route.aws_service.request_template
        success = merge({ "2\\d{2}" = { status = 200, template = "$input.json('$')" } }, route.aws_service.responses)
      },
    ) if contains(["sqs", "step_functions", "event_bus", "aws_service"], route.kind)
  }

  service_answers = {
    for key, service in local.services : key => merge(
      { default = { status = 500, template = "{\"message\":\"Internal server error\"}" } },
      service.success,
    )
  }

  answers = merge(
    { for key, answers in local.service_answers : key => { for pattern, answer in answers : pattern => merge(answer, { content_type = "application/json" }) } },
    { for key, route in local.routes : key => { default = { status = route.mock.status, template = route.mock.body, content_type = route.mock.content_type } } if route.kind == "mock" },
  )

  cors_origin  = var.cors == null ? null : length(var.cors.allow_origins) == 1 ? var.cors.allow_origins[0] : null
  cors_headers = var.cors == null ? {} : merge(local.cors_origin == null ? { Vary = "'Origin'" } : { Access-Control-Allow-Origin = "'${local.cors_origin}'" }, var.cors.allow_credentials ? { Access-Control-Allow-Credentials = "'true'" } : {})
  cors_script  = var.cors == null || local.cors_origin != null ? "" : "#set($origin = $input.params(\"Origin\"))#if($origin == \"\")#set($origin = $input.params(\"origin\"))#end#set($origins = ${jsonencode(var.cors.allow_origins)})#if($origins.contains($origin))#set($context.responseOverride.header.Access-Control-Allow-Origin = $origin)#end"

  preflight_paths = var.cors == null ? toset([]) : toset([for path in local.paths : path if !contains(keys(var.routes), "OPTIONS ${path}")])

  integrations = {
    for key, route in local.routes : key => { for field, value in merge(
      {
        timeoutInMillis      = route.timeout_seconds == null ? null : route.timeout_seconds * 1000
        cacheKeyParameters   = length(route.cache_key_parameters) == 0 ? null : [for name in route.cache_key_parameters : "method.request.${name}"]
        responseTransferMode = route.stream ? "STREAM" : null
      },
      route.kind != "function" ? null : {
        type                = "aws_proxy"
        httpMethod          = "POST"
        uri                 = local.function_uris[route.function][route.stream ? "stream" : "buffered"]
        passthroughBehavior = "when_no_match"
      },
      route.kind != "http" ? null : {
        type                = "http_proxy"
        httpMethod          = route.http.method == null ? route.method : route.http.method
        uri                 = route.http.url
        passthroughBehavior = "when_no_match"
        connectionType      = route.http.vpc_link == null ? "INTERNET" : "VPC_LINK"
        connectionId        = route.http.vpc_link == null ? null : local.vpc_link_ids[route.http.vpc_link]
        integrationTarget   = route.http.load_balancer_arn
        requestParameters = merge(
          { for name in route.path_parameters : "integration.request.path.${name}" => "method.request.path.${name}" if strcontains(route.http.url, "{${name}}") },
          { for header, value in route.http.headers : "integration.request.header.${header}" => value },
        )
      },
      !contains(keys(local.services), key) ? null : {
        type                = "aws"
        httpMethod          = local.services[key].method
        uri                 = local.services[key].uri
        credentials         = local.role_arn
        passthroughBehavior = local.services[key].message == null ? "when_no_match" : "never"
        requestTemplates    = local.services[key].message == null ? null : { "application/json" = local.services[key].message }
        requestParameters = merge(
          { for name in route.path_parameters : "integration.request.path.${name}" => "method.request.path.${name}" if route.kind == "aws_service" && strcontains(local.services[key].uri, "{${name}}") },
          { for header, value in local.services[key].headers : "integration.request.header.${header}" => value },
        )
      },
      route.kind != "mock" ? null : {
        type                = "mock"
        passthroughBehavior = "never"
        contentHandling     = "CONVERT_TO_TEXT"
        requestTemplates    = { "application/json" = "{\"statusCode\": 200}" }
      },
      !contains(keys(local.answers), key) ? null : {
        responses = { for pattern, answer in local.answers[key] : pattern => { for field, value in {
          contentHandling    = route.kind == "mock" ? "CONVERT_TO_TEXT" : null
          statusCode         = tostring(answer.status)
          responseParameters = { for header, value in local.cors_headers : "method.response.header.${header}" => value }
          responseTemplates  = { (answer.content_type) = "${local.cors_script}${answer.template}" }
        } : field => value if value != null } }
      },
    ) : field => value if value != null }
  }

  operations = {
    for key, route in local.routes : key => { for field, value in {
      operationId = route.operation_name
      description = route.description
      parameters = concat(
        [for name in route.path_parameters : { name = name, in = "path", required = true, schema = { type = "string" } }],
        [for name, required in route.parameters : { name = replace(name, "/^[a-z]+\\./", ""), in = startswith(name, "header.") ? "header" : "query", required = required, schema = { type = "string" } }],
      )
      requestBody = route.body_model == null ? null : {
        required = true
        content  = { for type in ["application/json", "$default"] : type => { schema = { "$ref" = "#/components/schemas/${route.body_model}" } } }
      }
      responses = contains(keys(local.answers), key) ? {
        for status in distinct([for answer in values(local.answers[key]) : tostring(answer.status)]) : status => {
          description = "${status} response"
          headers     = { for header in keys(local.cors_headers) : header => { schema = { type = "string" } } }
        }
        } : {
        "200" = {
          description = "200 response"
          headers     = {}
        }
      }
      security = concat(
        route.authorizer == "none" ? [] : [{ (route.authorizer) = route.scopes }],
        route.api_key_required ? [{ api_key = tolist([]) }] : [],
      )
      x-amazon-apigateway-request-validator = route.body_model != null ? (route.validates_input ? "all" : "body") : route.validates_input ? "parameters" : null
      x-amazon-apigateway-integration       = local.integrations[key]
    } : field => value if value != null }
  }

  preflights = {
    for path in local.preflight_paths : path => {
      responses = {
        "204" = {
          description = "204 response"
          headers     = { for header in concat(keys(local.cors_headers), ["Access-Control-Allow-Headers", "Access-Control-Allow-Methods", "Access-Control-Max-Age"]) : header => { schema = { type = "string" } } }
        }
      }
      x-amazon-apigateway-integration = {
        type                = "mock"
        passthroughBehavior = "never"
        contentHandling     = "CONVERT_TO_TEXT"
        requestTemplates    = { "application/json" = "{\"statusCode\": 200}" }
        responses = { default = {
          statusCode      = "204"
          contentHandling = "CONVERT_TO_TEXT"
          responseParameters = { for header, value in merge(local.cors_headers, {
            Access-Control-Allow-Headers = "'${join(",", var.cors.allow_headers)}'"
            Access-Control-Allow-Methods = "'${join(",", sort(distinct(flatten([for route in values(local.routes) : route.method == "ANY" ? ["DELETE", "GET", "HEAD", "PATCH", "POST", "PUT"] : [route.method] if route.path == path]))))},OPTIONS'"
            Access-Control-Max-Age       = "'${var.cors.max_age_seconds}'"
          }) : "method.response.header.${header}" => value }
          responseTemplates = { "application/json" = local.cors_script }
        } }
      }
    }
  }

  security_schemes = merge(
    { for name in ["iam"] : name => {
      type                         = "apiKey"
      name                         = "Authorization"
      in                           = "header"
      x-amazon-apigateway-authtype = "awsSigv4"
    } if contains([for route in values(var.routes) : route.authorizer], name) },
    { for name in ["api_key"] : name => {
      type = "apiKey"
      name = "x-api-key"
      in   = "header"
    } if anytrue([for route in values(var.routes) : route.api_key_required]) },
    { for label, authorizer in var.authorizers : label => {
      type                         = "apiKey"
      name                         = authorizer.jwt.header
      in                           = "header"
      x-amazon-apigateway-authtype = "jwt"
      x-amazon-apigateway-authorizer = {
        type = "jwt"
        jwtConfiguration = {
          defaultAlgorithms = authorizer.jwt.algorithms
          issuers = [for issuer in authorizer.jwt.issuers : {
            issuer    = issuer.issuer
            audiences = issuer.audiences
            additionalClaims = [for claim, value in issuer.claims : {
              claimName      = claim
              format         = "SINGLE_STRING"
              required       = true
              expectedValues = value == null ? [] : [value]
            }]
          }]
        }
      }
    } if authorizer.jwt != null },
    { for label, authorizer in var.authorizers : label => {
      type                         = "apiKey"
      name                         = authorizer.cognito.header
      in                           = "header"
      x-amazon-apigateway-authtype = "cognito_user_pools"
      x-amazon-apigateway-authorizer = {
        type         = "cognito_user_pools"
        providerARNs = authorizer.cognito.user_pool_arns
      }
    } if authorizer.cognito != null },
    { for label, authorizer in var.authorizers : label => {
      type                         = "apiKey"
      name                         = length(authorizer.lambda.sources) == 1 && startswith(join("", authorizer.lambda.sources), "header.") ? trimprefix(authorizer.lambda.sources[0], "header.") : "Unused"
      in                           = "header"
      x-amazon-apigateway-authtype = "custom"
      x-amazon-apigateway-authorizer = {
        type                         = "request"
        authorizerUri                = local.function_uris[authorizer.lambda.function].buffered
        authorizerResultTtlInSeconds = authorizer.lambda.cache_seconds
        identitySource               = join(", ", [for source in authorizer.lambda.sources : can(regex("^(header|querystring)\\.", source)) ? "method.request.${source}" : source])
      }
    } if authorizer.lambda != null },
  )

  error_headers = local.cors_origin == null ? {} : local.cors_headers

  gateway_responses = {
    for type in setunion(keys(var.gateway_responses), length(local.error_headers) == 0 ? [] : ["DEFAULT_4XX", "DEFAULT_5XX"]) : type => { for field, value in {
      statusCode         = try(tostring(var.gateway_responses[type].status), null)
      responseParameters = { for header, value in merge(local.error_headers, try(var.gateway_responses[type].headers, {})) : "gatewayresponse.header.${header}" => value }
      responseTemplates  = { "application/json" = try(var.gateway_responses[type].template, "{\"message\":$context.error.messageString}") }
    } : field => value if value != null }
  }

  own_document = yamldecode(var.openapi == null ? "{}" : var.openapi)

  document = {
    openapi = "3.0.1"
    info    = { title = local.rendered_name, version = "1.0" }
    paths = { for path in local.paths : path => merge(
      { for key, route in local.routes : route.method == "ANY" ? "x-amazon-apigateway-any-method" : lower(route.method) => local.operations[key] if route.path == path },
      { for method in ["options"] : method => local.preflights[path] if contains(local.preflight_paths, path) },
    ) }
    components = {
      securitySchemes = local.security_schemes
      schemas         = { for name, schema in var.models : name => jsondecode(schema) }
    }
    x-amazon-apigateway-request-validators = {
      all        = { validateRequestBody = true, validateRequestParameters = true }
      body       = { validateRequestBody = true, validateRequestParameters = false }
      parameters = { validateRequestBody = false, validateRequestParameters = true }
    }
    x-amazon-apigateway-gateway-responses = local.gateway_responses
  }

  own_gateway_responses = merge(try(local.own_document["x-amazon-apigateway-gateway-responses"], {}), local.gateway_responses)

  tls_settings = {
    x-amazon-apigateway-security-policy      = local.security_policy
    x-amazon-apigateway-endpoint-access-mode = local.access_mode
  }

  body = var.openapi == null ? jsonencode(merge(local.document, local.tls_settings, local.is_private ? {
    servers = [{ url = "/", x-amazon-apigateway-endpoint-configuration = { vpcEndpointIds = sort(values(var.endpoint.vpc_endpoints)) } }]
  } : null)) : jsonencode(merge(local.own_document, local.tls_settings, length(local.own_gateway_responses) == 0 ? null : { x-amazon-apigateway-gateway-responses = local.own_gateway_responses }))

  policy_principals = [for principal in var.access.principals : can(regex("^[0-9]{12}$", principal)) ? "arn:${local.partition}:iam::${principal}:root" : principal]
  vpc_endpoint_ids  = sort(distinct(concat(values(var.endpoint.vpc_endpoints), var.access.vpc_endpoint_ids)))
  has_iam_routes    = var.openapi != null || anytrue([for route in values(var.routes) : route.authorizer == "iam"])

  policy_statements = concat(
    [merge(
      {
        Sid       = "AllowRoutesWithoutIam"
        Effect    = "Allow"
        Principal = "*"
        Action    = "execute-api:Invoke"
        Resource  = "execute-api:/*"
      },
      local.has_iam_routes ? { Condition = { Null = { "aws:PrincipalArn" = "true" } } } : null,
    )],
    length(var.access.principals) == 0 ? [] : [{
      Sid       = "AllowPrincipals"
      Effect    = "Allow"
      Principal = { AWS = local.policy_principals }
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
    }],
    length(var.access.organization_ids) == 0 ? [] : [{
      Sid       = "AllowOrganizations"
      Effect    = "Allow"
      Principal = { AWS = "*" }
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = {
        StringEquals    = { "aws:PrincipalOrgID" = sort(var.access.organization_ids) }
        StringNotEquals = { "aws:PrincipalAccount" = local.account_id }
      }
    }],
    !local.is_private ? [] : [{
      Sid       = "DenyOtherVpcEndpoints"
      Effect    = "Deny"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { StringNotEquals = { "aws:SourceVpce" = local.vpc_endpoint_ids } }
    }],
    length(var.access.ip_ranges) == 0 ? [] : [{
      Sid       = "DenyOtherAddresses"
      Effect    = "Deny"
      Principal = "*"
      Action    = "execute-api:Invoke"
      Resource  = "execute-api:/*"
      Condition = { NotIpAddress = { (local.is_private ? "aws:VpcSourceIp" : "aws:SourceIp") = var.access.ip_ranges } }
    }],
  )

  policy = var.access.policy != null ? var.access.policy.json : jsonencode({ Version = "2012-10-17", Statement = local.policy_statements })

  domain_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*" },
      { Effect = "Deny", Principal = "*", Action = "execute-api:Invoke", Resource = "execute-api:/*", Condition = { StringNotEquals = { "aws:SourceVpce" = local.vpc_endpoint_ids } } },
    ]
  })

  version = sha1(jsonencode([
    var.openapi == null ? jsonencode({ for field, value in local.document : field => value if field != "info" }) : jsonencode(local.own_document), local.own_gateway_responses, local.policy,
    var.binary_media_types, var.compress_above_bytes, var.api_key_source, var.endpoint.type, var.endpoint.vpc_endpoints, local.default_endpoint,
  ]))

  uses_role = anytrue([for route in values(local.routes) : contains(["sqs", "step_functions", "event_bus", "aws_service"], route.kind)])
  role_arn  = var.role != null ? var.role.arn : one(module.role[*].arn)

  role_statements = { for sid, statement in {
    SendMessages        = { actions = ["sqs:SendMessage"], resources = [for route in values(local.routes) : route.sqs.queue_arn if route.kind == "sqs"] }
    StartExecutions     = { actions = ["states:StartExecution"], resources = [for route in values(local.routes) : route.step_functions.state_machine_arn if route.kind == "step_functions" && try(!route.step_functions.wait, false)] }
    StartSyncExecutions = { actions = ["states:StartSyncExecution"], resources = [for route in values(local.routes) : route.step_functions.state_machine_arn if route.kind == "step_functions" && try(route.step_functions.wait, false)] }
    PutEvents           = { actions = ["events:PutEvents"], resources = [for route in values(local.routes) : route.event_bus.arn if route.kind == "event_bus"] }
  } : sid => merge(statement, { resources = distinct(statement.resources), conditions = [] }) if length(statement.resources) > 0 }

  key_statements = { for sid, statement in {
    UseQueueKeys = {
      actions   = ["kms:Decrypt", "kms:GenerateDataKey"]
      resources = [for route in values(local.routes) : route.sqs.kms_key_arn if route.kind == "sqs" && try(route.sqs.kms_key_arn, null) != null]
      service   = "sqs"
    }
    UseStateMachineKeys = {
      actions   = ["kms:Decrypt"]
      resources = [for route in values(local.routes) : route.step_functions.kms_key_arn if route.kind == "step_functions" && try(route.step_functions.kms_key_arn, null) != null]
      service   = "states"
    }
    } : sid => {
    actions    = statement.actions
    resources  = distinct(statement.resources)
    conditions = [{ test = "StringLike", variable = "kms:ViaService", values = ["${statement.service}.*.${data.aws_partition.current.dns_suffix}"] }]
  } if length(statement.resources) > 0 }

  service_keys = sort([for key, route in local.routes : key if route.kind == "aws_service"])

  service_statements = { for index, key in local.service_keys : "Service${index + 1}" => {
    actions    = local.routes[key].aws_service.actions
    resources  = local.routes[key].aws_service.resources
    conditions = []
  } }

  throttling = var.throttling == null ? { rate = -1, burst = -1 } : var.throttling

  route_settings = { for key, route in local.routes : key => {
    path          = "${route.path == "/" ? "~1" : trimprefix(route.path, "/")}/${route.method}"
    rate          = route.throttling == null ? local.throttling.rate : route.throttling.rate
    burst         = route.throttling == null ? local.throttling.burst : route.throttling.burst
    cache_seconds = route.cache_seconds
  } if route.throttling != null || route.cache_seconds != null }

  iam_route_arns = var.openapi != null ? ["*"] : [for route in values(local.routes) : "${route.method == "ANY" ? "*" : route.method}${replace(route.path, "/\\{[^}]+\\}/", "*")}" if route.authorizer == "iam"]

  usage_plan_keys = merge([
    for label, plan in var.usage_plans : { for key, id in plan.api_key_ids : "${label}/${key}" => { plan = label, id = id } }
  ]...)

  alarm_settings = {
    server_errors = {
      description         = "More than ${lookup(var.alarms.thresholds, "server_errors", 0.05) * 100} percent of the requests of ${local.rendered_name} fail with a 5xx error. Look at the logs of the function or backend, and turn on execution_logs."
      metric_name         = "5XXError"
      statistic           = "Average"
      threshold           = 0.05
      comparison_operator = "GreaterThanThreshold"
      evaluation_periods  = 3
    }

    client_errors = {
      description         = "More than ${lookup(var.alarms.thresholds, "client_errors", 0.05) * 100} percent of the requests of ${local.rendered_name} get a 4xx error. Look for expired tokens, a removed route, a throttling limit (429) or an attack."
      metric_name         = "4XXError"
      statistic           = "Average"
      threshold           = 0.05
      comparison_operator = "GreaterThanThreshold"
      evaluation_periods  = 5
    }

    latency = {
      description         = "Callers of ${local.rendered_name} wait too long. If integration_latency is high too, look at the function or backend."
      metric_name         = "Latency"
      extended_statistic  = "p90"
      threshold           = 2500
      comparison_operator = "GreaterThanOrEqualToThreshold"
      evaluation_periods  = 5
    }

    integration_latency = {
      description         = "The function or backend behind ${local.rendered_name} answers slowly. Look at its own metrics."
      metric_name         = "IntegrationLatency"
      extended_statistic  = "p90"
      threshold           = 2000
      comparison_operator = "GreaterThanOrEqualToThreshold"
      evaluation_periods  = 5
    }

    few_requests = {
      description         = "${local.rendered_name} gets fewer requests than normal. Check its address, DNS and the callers."
      metric_name         = "Count"
      statistic           = "SampleCount"
      comparison_operator = "LessThanThreshold"
      evaluation_periods  = 10
      treat_missing_data  = "breaching"
    }
  }

  alarms = {
    for key, alarm in local.alarm_settings : key => merge({ treat_missing_data = "notBreaching" }, alarm, {
      namespace                                                                = "AWS/ApiGateway"
      dimensions                                                               = { ApiName = local.rendered_name, Stage = var.stage_name }
      period                                                                   = 60
      datapoints_to_alarm                                                      = alarm.evaluation_periods
      threshold                                                                = lookup(var.alarms.thresholds, key, try(alarm.threshold, null))
    }) if var.alarms.create && !contains(var.alarms.disabled, key) && (key != "few_requests" || contains(keys(var.alarms.thresholds), key))
  }

  access_log_format = jsonencode({
    requestId          = "$context.requestId"
    extendedRequestId  = "$context.extendedRequestId"
    requestTime        = "$context.requestTime"
    ip                 = "$context.identity.sourceIp"
    caller             = "$context.identity.userArn"
    principal          = "$context.authorizer.principalId"
    method             = "$context.httpMethod"
    route              = "$context.resourcePath"
    path               = "$context.path"
    status             = "$context.status"
    error              = "$context.error.message"
    errorType          = "$context.error.responseType"
    authorizerError    = "$context.authorizer.error"
    integrationStatus  = "$context.integration.status"
    integrationError   = "$context.integration.error"
    latency            = "$context.responseLatency"
    integrationLatency = "$context.integrationLatency"
    responseLength     = "$context.responseLength"
    wafResponse        = "$context.wafResponseCode"
    tls                = "$context.tlsVersion"
    canary             = "$context.isCanaryRequest"
  })
}
