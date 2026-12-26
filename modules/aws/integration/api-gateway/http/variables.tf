variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the API and replaces its role and log groups."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change renames the API and replaces its role and log groups."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the API and replaces its role and log groups."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of everything that the module creates. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "description" {
  description = "What the API is for."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.description, "-")) <= 1024
    error_message = "description must be at most 1024 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "protocol" {
  description = "HTTP for normal requests, or WEBSOCKET for open connections where the server can send messages. A change replaces the API and its address."
  type        = string
  default     = "HTTP"
  nullable    = false

  validation {
    condition     = contains(["HTTP", "WEBSOCKET"], var.protocol)
    error_message = "protocol must be HTTP or WEBSOCKET. Got \"${var.protocol}\"."
  }
}

variable "routes" {
  description = "What the API answers: route key, such as GET /orders/{id}, to its target and who may call it. One target: lambda, url, private (ALB, NLB or Cloud Map in your VPC), aws_service or mock. authorizer is a label of authorizers, iam or none. See the README for every field."
  type = map(object({
    lambda = optional(object({
      arn               = string
      create_permission = optional(bool, true)
    }))
    url = optional(string)
    private = optional(object({
      arn             = string
      vpc_link        = string
      tls_server_name = optional(string)
      plain_http      = optional(bool, false)
    }))
    aws_service = optional(object({
      action        = string
      arn           = string
      parameters    = optional(map(string), {})
      body_template = optional(string)
      kms_key_arn   = optional(string)
    }))
    mock                = optional(bool, false)
    authorizer          = optional(string)
    scopes              = optional(set(string), [])
    throttling          = optional(object({ rate = number, burst = number }))
    method              = optional(string)
    timeout_seconds     = optional(number)
    request_parameters  = optional(map(string), {})
    response_parameters = optional(map(map(string)), {})
    reply               = optional(bool, false)
    response_template   = optional(string)
    message_schema      = optional(string)
  }))
  nullable = false

  validation {
    condition     = length(var.routes) > 0
    error_message = "routes needs at least one entry."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : var.protocol == "HTTP" ? can(regex("^(\\$default|(ANY|DELETE|GET|HEAD|OPTIONS|PATCH|POST|PUT) /[^ ]*)$", key)) : can(regex("^[^ ]{1,128}$", key))])
    error_message = "The key of a route is the method and path with HTTP, such as GET /orders/{id}, or $default. With WEBSOCKET it is $connect, $disconnect, $default or a word without spaces. Wrong: ${join(", ", [for key, route in var.routes : key if !(var.protocol == "HTTP" ? can(regex("^(\\$default|(ANY|DELETE|GET|HEAD|OPTIONS|PATCH|POST|PUT) /[^ ]*)$", key)) : can(regex("^[^ ]{1,128}$", key)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : length([for target in [route.lambda, route.private, route.aws_service] : target if target != null]) + (route.mock ? 1 : 0) + (route.url == null ? 0 : 1) == 1])
    error_message = "Each route needs exactly one target: lambda, url, private, aws_service or mock. Wrong: ${join(", ", [for key, route in var.routes : key if !(length([for target in [route.lambda, route.private, route.aws_service] : target if target != null]) + (route.mock ? 1 : 0) + (route.url == null ? 0 : 1) == 1)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : var.protocol != "HTTP" || route.authorizer != null])
    error_message = "Every HTTP route needs authorizer: a label of authorizers, iam, or none when everybody on the internet may call it. Wrong: ${join(", ", [for key, route in var.routes : key if !(var.protocol != "HTTP" || route.authorizer != null)])}."
  }

  validation {
    condition     = var.protocol != "WEBSOCKET" || try(var.routes["$connect"].authorizer, null) != null
    error_message = "A WEBSOCKET API needs the route $connect with authorizer: a label of authorizers, iam, or none when everybody on the internet may connect."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : var.protocol != "WEBSOCKET" || key == "$connect" || route.authorizer == null])
    error_message = "AWS checks a WebSocket client only when it connects, so authorizer is only for the route $connect. Wrong: ${join(", ", [for key, route in var.routes : key if !(var.protocol != "WEBSOCKET" || key == "$connect" || route.authorizer == null)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : contains(["iam", "none"], coalesce(route.authorizer, "none")) || contains(keys(var.authorizers), coalesce(route.authorizer, "none"))])
    error_message = "authorizer must be a label of authorizers, iam or none. Wrong: ${join(", ", [for key, route in var.routes : key if !(contains(["iam", "none"], coalesce(route.authorizer, "none")) || contains(keys(var.authorizers), coalesce(route.authorizer, "none")))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : length(route.scopes) == 0 || try(var.authorizers[route.authorizer].jwt, null) != null && length(route.scopes) <= 10])
    error_message = "scopes needs an authorizer with jwt, and has at most 10 entries. Wrong: ${join(", ", [for key, route in var.routes : key if !(length(route.scopes) == 0 || try(var.authorizers[route.authorizer].jwt, null) != null && length(route.scopes) <= 10)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", route.lambda.arn))])
    error_message = "lambda.arn must be the ARN of a Lambda function, with or without an alias or version. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", route.lambda.arn)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.url == null || can(regex("^https://[^ ]+$", route.url))])
    error_message = "url must start with https://. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.url == null || can(regex("^https://[^ ]+$", route.url)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.private == null || var.protocol == "HTTP"])
    error_message = "private works only with the protocol HTTP. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.private == null || var.protocol == "HTTP")])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.private == null || can(regex("^arn:aws[a-z-]*:(elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:listener/(app|net)/|servicediscovery:[a-z0-9-]+:[0-9]{12}:service/)[^ ]+$", route.private.arn))])
    error_message = "private.arn must be the ARN of a listener of an ALB or NLB, or of a Cloud Map service. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.private == null || can(regex("^arn:aws[a-z-]*:(elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:listener/(app|net)/|servicediscovery:[a-z0-9-]+:[0-9]{12}:service/)[^ ]+$", route.private.arn)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.private == null || contains(keys(var.vpc_links), try(route.private.vpc_link, "-"))])
    error_message = "private.vpc_link must be a label of vpc_links. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.private == null || contains(keys(var.vpc_links), try(route.private.vpc_link, "-")))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.private == null || try(route.private.plain_http == (route.private.tls_server_name == null), false)])
    error_message = "private needs tls_server_name, the name in the certificate of the listener, or plain_http = true for a listener without TLS. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.private == null || try(route.private.plain_http == (route.private.tls_server_name == null), false))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.aws_service == null || try(can(regex("^[a-z0-9-]+:[A-Za-z]+$", route.aws_service.action)) && split(":", route.aws_service.arn)[2] == split(":", route.aws_service.action)[0] && !strcontains(route.aws_service.arn, ":event-busv2/"), false)])
    error_message = "aws_service.action must look like sqs:SendMessage, and aws_service.arn must be an ARN of the same service. An event bus must have event-bus in its ARN, not event-busv2. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.aws_service == null || try(can(regex("^[a-z0-9-]+:[A-Za-z]+$", route.aws_service.action)) && split(":", route.aws_service.arn)[2] == split(":", route.aws_service.action)[0] && !strcontains(route.aws_service.arn, ":event-busv2/"), false))])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : route.aws_service == null || var.protocol != "HTTP" || contains(keys(local.http_service_actions), try(route.aws_service.action, "-"))])
    error_message = "aws_service.action of an HTTP API must be one of ${join(", ", keys(local.http_service_actions))}. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.aws_service == null || var.protocol != "HTTP" || contains(keys(local.http_service_actions), try(route.aws_service.action, "-")))])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : route.aws_service == null || var.protocol != "HTTP" || try(length(setsubtract(local.http_service_actions[route.aws_service.action].required, keys(route.aws_service.parameters))) == 0 && length(setsubtract(keys(route.aws_service.parameters), concat(local.http_service_actions[route.aws_service.action].required, local.http_service_actions[route.aws_service.action].optional))) == 0, !contains(keys(local.http_service_actions), route.aws_service.action))])
    error_message = "aws_service.parameters must have the parameters that the action needs, see the README. The module sets QueueUrl, EventBusName, StreamName, StateMachineArn and Region from aws_service.arn. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.aws_service == null || var.protocol != "HTTP" || try(length(setsubtract(local.http_service_actions[route.aws_service.action].required, keys(route.aws_service.parameters))) == 0 && length(setsubtract(keys(route.aws_service.parameters), concat(local.http_service_actions[route.aws_service.action].required, local.http_service_actions[route.aws_service.action].optional))) == 0, !contains(keys(local.http_service_actions), route.aws_service.action)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : !(var.protocol == "HTTP" && try(route.aws_service.action == "sqs:SendMessage" && endswith(route.aws_service.arn, ".fifo"), false)) || contains(keys(try(route.aws_service.parameters, {})), "MessageGroupId")])
    error_message = "sqs:SendMessage to a FIFO queue needs aws_service.parameters.MessageGroupId, or SQS refuses every message. Wrong: ${join(", ", [for key, route in var.routes : key if !(!(var.protocol == "HTTP" && try(route.aws_service.action == "sqs:SendMessage" && endswith(route.aws_service.arn, ".fifo"), false)) || contains(keys(try(route.aws_service.parameters, {})), "MessageGroupId"))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.aws_service == null || (var.protocol == "HTTP" ? try(route.aws_service.body_template, null) == null : try(route.aws_service.body_template != null && length(route.aws_service.parameters) == 0, false))])
    error_message = "aws_service takes parameters with HTTP, and body_template with WEBSOCKET. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.aws_service == null || (var.protocol == "HTTP" ? try(route.aws_service.body_template, null) == null : try(route.aws_service.body_template != null && length(route.aws_service.parameters) == 0, false)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.aws_service.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", route.aws_service.kms_key_arn))])
    error_message = "aws_service.kms_key_arn must be a KMS key ARN. Wrong: ${join(", ", [for key, route in var.routes : key if !(try(route.aws_service.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", route.aws_service.kms_key_arn)))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.method == null || (route.url != null || route.private != null) && contains(["ANY", "DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"], coalesce(route.method, "-"))])
    error_message = "method is only for url and private, and must be ANY, DELETE, GET, HEAD, OPTIONS, PATCH, POST or PUT. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.method == null || (route.url != null || route.private != null) && contains(["ANY", "DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"], coalesce(route.method, "-")))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.timeout_seconds >= 0.05 && route.timeout_seconds <= local.max_timeout_seconds, route.timeout_seconds == null)])
    error_message = "timeout_seconds must be 0.05 to 30 with HTTP, and 0.05 to 29 with WEBSOCKET. Wrong: ${join(", ", [for key, route in var.routes : key if !(try(route.timeout_seconds >= 0.05 && route.timeout_seconds <= local.max_timeout_seconds, route.timeout_seconds == null))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.throttling.rate >= 1 && route.throttling.burst >= 1 && floor(route.throttling.burst) == route.throttling.burst, route.throttling == null)])
    error_message = "throttling needs rate and burst, both at least 1, and burst a whole number. Wrong: ${join(", ", [for key, route in var.routes : key if !(try(route.throttling.rate >= 1 && route.throttling.burst >= 1 && floor(route.throttling.burst) == route.throttling.burst, route.throttling == null))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : length(route.request_parameters) == 0 || !(var.protocol == "HTTP" && route.aws_service != null)])
    error_message = "An HTTP route with aws_service uses aws_service.parameters, not request_parameters. Wrong: ${join(", ", [for key, route in var.routes : key if !(length(route.request_parameters) == 0 || !(var.protocol == "HTTP" && route.aws_service != null))])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : length(route.response_parameters) == 0 || var.protocol == "HTTP" && alltrue([for status in keys(route.response_parameters) : can(regex("^[2-5][0-9]{2}$", status))])])
    error_message = "response_parameters works only with the protocol HTTP, and its keys are status codes from 200 to 599. Wrong: ${join(", ", [for key, route in var.routes : key if !(length(route.response_parameters) == 0 || var.protocol == "HTTP" && alltrue([for status in keys(route.response_parameters) : can(regex("^[2-5][0-9]{2}$", status))]))])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : var.protocol == "WEBSOCKET" || !route.mock && !route.reply && route.message_schema == null && route.response_template == null])
    error_message = "mock, reply, message_schema and response_template work only with the protocol WEBSOCKET. Wrong: ${join(", ", [for key, route in var.routes : key if !(var.protocol == "WEBSOCKET" || !route.mock && !route.reply && route.message_schema == null && route.response_template == null)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.response_template == null || route.mock || route.aws_service != null])
    error_message = "response_template is only for mock and aws_service. A function or url gives its own answer. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.response_template == null || route.mock || route.aws_service != null)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : route.message_schema == null || can(jsondecode(route.message_schema)) && length(coalesce(route.message_schema, "-")) <= 32768])
    error_message = "message_schema must be JSON with at most 32768 characters. Wrong: ${join(", ", [for key, route in var.routes : key if !(route.message_schema == null || can(jsondecode(route.message_schema)) && length(coalesce(route.message_schema, "-")) <= 32768)])}."
  }
}

variable "authorizers" {
  description = "Label to a check of the caller. jwt: tokens of Cognito or another OpenID Connect provider, only HTTP. lambda: your own function; an HTTP function answers { isAuthorized = true } and gets format 2.0. sources says where the token is, such as header.Authorization or querystring.token. cache_seconds is 0, so that every request is checked. Routes name the label in authorizer."
  type = map(object({
    jwt = optional(object({
      issuer    = string
      audiences = set(string)
      sources   = optional(list(string), ["header.Authorization"])
    }))
    lambda = optional(object({
      arn               = string
      create_permission = optional(bool, true)
      sources           = optional(list(string), ["header.Authorization"])
      simple_response   = optional(bool)
      cache_seconds     = optional(number)
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key, authorizer in var.authorizers : can(regex("^[A-Za-z0-9_-]{1,128}$", key)) && !contains(["iam", "none"], key)])
    error_message = "The label of an authorizer must be 1 to 128 letters, digits, _ and -, and not iam or none. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(can(regex("^[A-Za-z0-9_-]{1,128}$", key)) && !contains(["iam", "none"], key))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : (authorizer.jwt == null) != (authorizer.lambda == null)])
    error_message = "Each authorizer needs either jwt or lambda. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !((authorizer.jwt == null) != (authorizer.lambda == null))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : authorizer.jwt == null || var.protocol == "HTTP"])
    error_message = "jwt works only with the protocol HTTP. For a WebSocket API check the token in a function: use lambda. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(authorizer.jwt == null || var.protocol == "HTTP")])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : authorizer.jwt == null || try(can(regex("^https://[^ ]+$", authorizer.jwt.issuer)) && length(authorizer.jwt.audiences) >= 1 && length(authorizer.jwt.audiences) <= 50, false)])
    error_message = "jwt.issuer must start with https://, and jwt.audiences must have 1 to 50 entries. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(authorizer.jwt == null || try(can(regex("^https://[^ ]+$", authorizer.jwt.issuer)) && length(authorizer.jwt.audiences) >= 1 && length(authorizer.jwt.audiences) <= 50, false))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : authorizer.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", authorizer.lambda.arn))])
    error_message = "lambda.arn must be the ARN of a Lambda function, with or without an alias or version. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(authorizer.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", authorizer.lambda.arn)))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : authorizer.lambda == null || var.protocol == "HTTP" || try(authorizer.lambda.simple_response == null && authorizer.lambda.cache_seconds == null, false)])
    error_message = "lambda.simple_response and lambda.cache_seconds work only with the protocol HTTP. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(authorizer.lambda == null || var.protocol == "HTTP" || try(authorizer.lambda.simple_response == null && authorizer.lambda.cache_seconds == null, false))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.lambda.cache_seconds, null) == null || try(authorizer.lambda.cache_seconds >= 0 && authorizer.lambda.cache_seconds <= 3600 && (authorizer.lambda.cache_seconds == 0 || length(authorizer.lambda.sources) > 0), false)])
    error_message = "lambda.cache_seconds must be 0 to 3600, and more than 0 needs sources. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(try(authorizer.lambda.cache_seconds, null) == null || try(authorizer.lambda.cache_seconds >= 0 && authorizer.lambda.cache_seconds <= 3600 && (authorizer.lambda.cache_seconds == 0 || length(authorizer.lambda.sources) > 0), false))])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : alltrue([for source in concat(try(authorizer.jwt.sources, []), try(authorizer.lambda.sources, [])) : can(regex("^(header|querystring|context)\\.[^ ]+$", source))]) && length(try(authorizer.jwt.sources, ["one"])) == 1])
    error_message = "sources must look like header.Authorization, querystring.token or context.routeKey, and jwt takes exactly one. Wrong: ${join(", ", [for key, authorizer in var.authorizers : key if !(alltrue([for source in concat(try(authorizer.jwt.sources, []), try(authorizer.lambda.sources, [])) : can(regex("^(header|querystring|context)\\.[^ ]+$", source))]) && length(try(authorizer.jwt.sources, ["one"])) == 1)])}."
  }
}

variable "route_selection_expression" {
  description = "WebSocket only: the field of a message that names the route. Null is $request.body.action, so { \"action\": \"send\" } goes to the route send."
  type        = string
  default     = null

  validation {
    condition     = var.route_selection_expression == null || var.protocol == "WEBSOCKET" && can(regex("^\\$\\{?request\\.", var.route_selection_expression))
    error_message = "route_selection_expression works only with the protocol WEBSOCKET, and must start with $request. Got \"${coalesce(var.route_selection_expression, "null")}\"."
  }
}

variable "cors" {
  description = "HTTP only: which websites may call the API from a browser. Null turns it off. API Gateway then answers the OPTIONS requests itself and ignores the CORS headers of your backend."
  type = object({
    allow_origins     = set(string)
    allow_methods     = optional(set(string), ["GET"])
    allow_headers     = optional(set(string), ["authorization", "content-type"])
    expose_headers    = optional(set(string), [])
    allow_credentials = optional(bool, false)
    max_age_seconds   = optional(number, 300)
  })
  default = null

  validation {
    condition     = var.cors == null || var.protocol == "HTTP"
    error_message = "cors works only with the protocol HTTP."
  }

  validation {
    condition     = var.cors == null || try(length(var.cors.allow_origins) > 0 && alltrue([for origin in var.cors.allow_origins : can(regex("^(\\*|https?://[^ /]+)$", origin))]), false)
    error_message = "cors.allow_origins needs at least one address such as https://www.example.com, without / at the end, or *."
  }

  validation {
    condition     = var.cors == null || try(!var.cors.allow_credentials || !contains(var.cors.allow_origins, "*"), false)
    error_message = "cors.allow_credentials does not work with the origin *, because browsers refuse it. Name the origins."
  }

  validation {
    condition     = var.cors == null || try(length(setsubtract(var.cors.allow_methods, ["*", "DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"])) == 0 && length(var.cors.allow_methods) > 0, false)
    error_message = "cors.allow_methods must have one or more of DELETE, GET, HEAD, OPTIONS, PATCH, POST and PUT, or *."
  }

  validation {
    condition     = var.cors == null || try(var.cors.max_age_seconds >= 0 && var.cors.max_age_seconds <= 86400, false)
    error_message = "cors.max_age_seconds must be 0 to 86400."
  }
}

variable "stage_name" {
  description = "Name of the one stage. Null is $default with HTTP, which adds nothing to the address, and live with WEBSOCKET. A change replaces the stage and changes the address that AWS made."
  type        = string
  default     = null

  validation {
    condition     = var.stage_name == null || can(regex("^[A-Za-z0-9_-]{1,128}$", var.stage_name)) || var.protocol == "HTTP" && var.stage_name == "$default"
    error_message = "stage_name must be 1 to 128 letters, digits, _ and -. $default is allowed only with HTTP. Got \"${coalesce(var.stage_name, "null")}\"."
  }
}

variable "throttling" {
  description = "Most requests a second (rate) and at the same moment (burst) for each route without its own throttling. Clients above it get the answer 429. Null (default) sets no limit, and only the limit of the account for all APIs together counts."
  type = object({
    rate  = number
    burst = number
  })
  default = null

  validation {
    condition     = var.throttling == null ? true : try(var.throttling.rate >= 1 && var.throttling.burst >= 1 && floor(var.throttling.burst) == var.throttling.burst, false)
    error_message = "throttling.rate and throttling.burst must be at least 1, and burst a whole number. Got ${try("${var.throttling.rate} and ${var.throttling.burst}", "null")}."
  }
}

variable "detailed_metrics" {
  description = "CloudWatch metrics for each route and not only for the whole API. Costs money, so it is off."
  type        = bool
  default     = false
  nullable    = false
}

variable "ip_address_type" {
  description = "Who can reach the API and its domain: dualstack for IPv4 and IPv6, or ipv4."
  type        = string
  default     = "dualstack"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "dualstack"], var.ip_address_type)
    error_message = "ip_address_type must be ipv4 or dualstack. Got \"${var.ip_address_type}\"."
  }
}

variable "domain" {
  description = "Your own domain. This call creates the domain with certificate_arn, an ACM certificate in the same Region. With create = false the domain exists already, and this API only gets base_path on it. The address that AWS made is then turned off, unless keep_default_endpoint = true. mutual_tls asks every client for a certificate that your truststore in S3 knows."
  type = object({
    name                      = string
    create                    = optional(bool, true)
    certificate_arn           = optional(string)
    ownership_certificate_arn = optional(string)
    base_path                 = optional(string)
    keep_default_endpoint     = optional(bool, false)
    mutual_tls = optional(object({
      truststore_uri     = string
      truststore_version = optional(string)
    }))
  })
  default = null

  validation {
    condition     = var.domain == null || can(regex("^(\\*\\.)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z]{2,63}$", var.domain.name))
    error_message = "domain.name must be a name in lowercase, such as api.example.com or *.example.com."
  }

  validation {
    condition     = try(var.domain.base_path, null) == null || can(regex(var.protocol == "HTTP" ? "^[A-Za-z0-9$_.+!*'()-]+(/[A-Za-z0-9$_.+!*'()-]+)*$" : "^[A-Za-z0-9$_.+!*'()-]+$", var.domain.base_path)) && length(try(var.domain.base_path, "")) <= 300
    error_message = "domain.base_path must be at most 300 letters, digits and $ - _ . + ! * ' ( ), without / at the start and end. With WEBSOCKET it has no / at all."
  }

  validation {
    condition     = var.domain == null || try(var.domain.create ? var.domain.certificate_arn != null : var.domain.certificate_arn == null && var.domain.ownership_certificate_arn == null && var.domain.mutual_tls == null, false)
    error_message = "domain needs certificate_arn. With create = false the domain exists already: leave out certificate_arn, ownership_certificate_arn and mutual_tls."
  }

  validation {
    condition     = var.domain == null || alltrue([for arn in try([var.domain.certificate_arn, var.domain.ownership_certificate_arn], []) : arn == null || can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[A-Za-z0-9-]+$", arn))])
    error_message = "domain.certificate_arn and ownership_certificate_arn must be ARNs of ACM certificates."
  }

  validation {
    condition     = try(var.domain.mutual_tls, null) == null || can(regex("^s3://[^/ ]+/[^ ]+$", var.domain.mutual_tls.truststore_uri))
    error_message = "domain.mutual_tls.truststore_uri must look like s3://<bucket>/<file>.pem."
  }

  validation {
    condition     = try(var.domain.mutual_tls, null) == null || try(!var.domain.keep_default_endpoint, false)
    error_message = "domain.mutual_tls does not work with keep_default_endpoint = true, because callers could use the address of AWS without a certificate."
  }
}

variable "vpc_links" {
  description = "HTTP only: ways into your VPC for routes with private. Label to { subnet_ids, security_group_ids } to make one, or { existing = { id } } to use one of another API. The security groups must allow the way out to the listener. A change of subnets or security groups replaces the link."
  type = map(object({
    existing           = optional(object({ id = string }))
    subnet_ids         = optional(set(string), [])
    security_group_ids = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.vpc_links) == 0 || var.protocol == "HTTP"
    error_message = "vpc_links works only with the protocol HTTP."
  }

  validation {
    condition     = alltrue([for key, link in var.vpc_links : can(regex("^[a-z0-9-]{1,30}$", key)) && try(link.existing != null ? length(link.subnet_ids) + length(link.security_group_ids) == 0 : length(link.subnet_ids) >= 2 && length(link.security_group_ids) >= 1, false)])
    error_message = "Each entry of vpc_links needs a label of 1 to 30 lowercase letters, digits and -, and either two or more subnet_ids in different zones with at least one of security_group_ids, or only existing. Got ${join(", ", keys(var.vpc_links))}."
  }
}

variable "role" {
  description = "Your own role for the routes with aws_service. Null lets the module create one with rights only for the ARNs of these routes."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role."
  }
}

variable "managed_policy_arns" {
  description = "More IAM policies for the role that the module creates."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.managed_policy_arns) == 0 || var.role == null && alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies, and does not work with your own role."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy that limits the role that the module creates."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || var.role == null && can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy, and does not work with your own role. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "access_logs" {
  description = "One log line for each request or message, off by default: set create = true. retention_in_days is 3. format is null for JSON with the most useful fields."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    format            = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.access_logs.retention_in_days)
    error_message = "access_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.access_logs.retention_in_days}."
  }

  validation {
    condition     = var.access_logs.format == null || can(regex("^[^\n]+$", var.access_logs.format)) && length(coalesce(var.access_logs.format, "-")) <= 3072
    error_message = "access_logs.format must be one line of at most 3072 characters."
  }
}

variable "execution_logs" {
  description = "WebSocket only: logs of what API Gateway does with each message, off by default. level is ERROR or INFO. full_messages = true also writes the whole messages, with personal data in them. retention_in_days is 3."
  type = object({
    create            = optional(bool, false)
    level             = optional(string, "ERROR")
    full_messages     = optional(bool, false)
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.execution_logs.create || var.protocol == "WEBSOCKET"
    error_message = "execution_logs works only with the protocol WEBSOCKET. AWS has no such logs for HTTP APIs."
  }

  validation {
    condition     = contains(["ERROR", "INFO"], var.execution_logs.level)
    error_message = "execution_logs.level must be ERROR or INFO. Got \"${var.execution_logs.level}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.execution_logs.retention_in_days)
    error_message = "execution_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.execution_logs.retention_in_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log groups: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. The API itself stores no data."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log groups, in the same account and Region. Needed only when logs are on and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (local.has_logs && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when access_logs.create or execution_logs.create is true and encryption is customer_key."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. HTTP: server_errors (5 in 5 minutes), latency (p99, 5000 ms), and only with an entry in thresholds client_errors and requests. WEBSOCKET: integration_errors (5), execution_errors (1), backend_latency (p99, 5000 ms), and only with an entry in thresholds client_errors, connections and messages. disabled skips single keys."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), keys(local.alarm_catalog))) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.disabled and thresholds take these keys with ${var.protocol}: ${join(", ", keys(local.alarm_catalog))}. Thresholds must be greater than 0. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}
