variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the API and makes the roles and log groups again."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. The metrics of AWS use this name, so give each REST API of the account its own."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 45
    error_message = "The name <application>-<environment>-<name> must be at most 45 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "description" {
  description = "What the API does, for the console and the documentation."
  type        = string
  default     = "REST API"
  nullable    = false

  validation {
    condition     = length(var.description) >= 1 && length(var.description) <= 1024
    error_message = "description must have 1 to 1024 characters. Got ${length(var.description)}."
  }
}

variable "routes" {
  description = "The API: \"<METHOD> <path>\", such as \"GET /orders/{id}\", to who may call it (authorizer) and what answers. authorizer is required: none for everybody, iam, or a key of authorizers. Exactly one of function (a key of functions), http, sqs, step_functions, event_bus, aws_service and mock answers. parameters is \"querystring.<name>\" or \"header.<name>\" to true when required. body_model is a key of models. throttling = { rate, burst } is the limit of this route, and cache_seconds keeps its answers that long and needs cache. Use either routes or openapi."
  type = map(object({
    authorizer           = string
    scopes               = optional(list(string), [])
    api_key_required     = optional(bool, false)
    operation_name       = optional(string, null)
    description          = optional(string, null)
    parameters           = optional(map(bool), {})
    body_model           = optional(string, null)
    cache_key_parameters = optional(list(string), [])
    cache_seconds        = optional(number, null)
    timeout_seconds      = optional(number, null)
    throttling           = optional(object({ rate = number, burst = number }), null)
    stream               = optional(bool, false)
    function             = optional(string, null)
    http = optional(object({
      url               = string
      method            = optional(string, null)
      headers           = optional(map(string), {})
      vpc_link          = optional(string, null)
      load_balancer_arn = optional(string, null)
    }), null)
    sqs = optional(object({
      queue_arn        = string
      kms_key_arn      = optional(string, null)
      message_group_id = optional(string, null)
    }), null)
    step_functions = optional(object({
      state_machine_arn = string
      wait              = optional(bool, false)
      kms_key_arn       = optional(string, null)
    }), null)
    event_bus = optional(object({
      arn         = string
      source      = string
      detail_type = string
    }), null)
    aws_service = optional(object({
      service          = string
      action           = optional(string, null)
      path             = optional(string, null)
      method           = optional(string, "POST")
      actions          = list(string)
      resources        = list(string)
      headers          = optional(map(string), {})
      request_template = optional(string, null)
      responses = optional(map(object({
        status   = number
        template = optional(string, "")
      })), {})
    }), null)
    mock = optional(object({
      status       = optional(number, 200)
      body         = optional(string, "")
      content_type = optional(string, "application/json")
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = (length(var.routes) > 0) != (var.openapi != null)
    error_message = "Set either routes or openapi, and only one of them."
  }

  validation {
    condition     = alltrue([for key in keys(var.routes) : can(regex("^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|ANY) /(([A-Za-z0-9_.,:-]+|\\{[A-Za-z0-9_.-]+\\})(/([A-Za-z0-9_.,:-]+|\\{[A-Za-z0-9_.-]+\\}))*(/\\{[A-Za-z0-9_.-]+\\+\\})?|\\{[A-Za-z0-9_.-]+\\+\\})?$", key))])
    error_message = "routes keys must be \"<METHOD> <path>\", such as \"GET /orders/{id}\" or \"ANY /{proxy+}\". Got ${join(", ", keys(var.routes))}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(length([for target in [route.function, route.http, route.sqs, route.step_functions, route.event_bus, route.aws_service, route.mock] : true if target != null]) == 1, false)])
    error_message = "Each route needs exactly one of function, http, sqs, step_functions, event_bus, aws_service and mock. Wrong: ${join(", ", [for key, route in var.routes : key if !try(length([for target in [route.function, route.http, route.sqs, route.step_functions, route.event_bus, route.aws_service, route.mock] : true if target != null]) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(contains(concat(["none", "iam"], keys(var.authorizers)), route.authorizer), false)])
    error_message = "routes[*].authorizer must be none, iam or a key of authorizers (${join(", ", keys(var.authorizers))}). Wrong: ${join(", ", [for key, route in var.routes : key if !try(contains(concat(["none", "iam"], keys(var.authorizers)), route.authorizer), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(length(route.scopes) == 0 || var.authorizers[route.authorizer].lambda == null, false)])
    error_message = "routes[*].scopes work only with an authorizer of the kind jwt or cognito. Wrong: ${join(", ", [for key, route in var.routes : key if !try(length(route.scopes) == 0 || var.authorizers[route.authorizer].lambda == null, false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.function == null || contains(keys(var.functions), route.function), false)])
    error_message = "routes[*].function must be a key of functions (${join(", ", keys(var.functions))}). Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.function == null || contains(keys(var.functions), route.function), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.body_model == null || contains(keys(var.models), route.body_model), false)])
    error_message = "routes[*].body_model must be a key of models (${join(", ", keys(var.models))}). Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.body_model == null || contains(keys(var.models), route.body_model), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(alltrue([for name in keys(route.parameters) : can(regex("^(querystring|header)\\.[^ ]+$", name))]), false)])
    error_message = "routes[*].parameters keys must be querystring.<name> or header.<name>. Wrong: ${join(", ", [for key, route in var.routes : key if !try(alltrue([for name in keys(route.parameters) : can(regex("^(querystring|header)\\.[^ ]+$", name))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(alltrue([for name in route.cache_key_parameters : contains(keys(route.parameters), name) || can(regex("^path\\.", name)) && length(regexall("\\{${trimprefix(name, "path.")}\\+?\\}", key)) > 0]), false)])
    error_message = "routes[*].cache_key_parameters must be keys of parameters, or path.<name> for a {name} of the path. Wrong: ${join(", ", [for key, route in var.routes : key if !try(alltrue([for name in route.cache_key_parameters : contains(keys(route.parameters), name) || can(regex("^path\\.", name)) && length(regexall("\\{${trimprefix(name, "path.")}\\+?\\}", key)) > 0]), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(!route.stream || route.function != null || route.http != null, false)])
    error_message = "routes[*].stream works only with function and http. Wrong: ${join(", ", [for key, route in var.routes : key if !try(!route.stream || route.function != null || route.http != null, false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.timeout_seconds == null || route.mock == null && route.timeout_seconds >= 0.05 && route.timeout_seconds <= (route.stream ? 900 : 300), false)])
    error_message = "routes[*].timeout_seconds must be 0.05 to 300, with stream up to 900, and not with mock. More than 29 without stream needs a higher AWS quota. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.timeout_seconds == null || route.mock == null && route.timeout_seconds >= 0.05 && route.timeout_seconds <= (route.stream ? 900 : 300), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.http == null || can(regex("^https?://[^ ]+$", route.http.url)) && (route.http.vpc_link != null || startswith(route.http.url, "https://")), false)])
    error_message = "routes[*].http.url must start with https://. http:// is allowed only with vpc_link, inside your VPC. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.http == null || can(regex("^https?://[^ ]+$", route.http.url)) && (route.http.vpc_link != null || startswith(route.http.url, "https://")), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.http == null || route.http.method == null || contains(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS", "ANY"], route.http.method), false)])
    error_message = "routes[*].http.method must be GET, POST, PUT, PATCH, DELETE, HEAD, OPTIONS or ANY. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.http == null || route.http.method == null || contains(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS", "ANY"], route.http.method), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.http == null || route.http.vpc_link == null && route.http.load_balancer_arn == null || contains(keys(var.vpc_links), route.http.vpc_link) && can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/(app|net)/.+$", route.http.load_balancer_arn)), false)])
    error_message = "routes[*].http with vpc_link needs a key of vpc_links (${join(", ", keys(var.vpc_links))}) and load_balancer_arn, the ARN of an Application or Network Load Balancer. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.http == null || route.http.vpc_link == null && route.http.load_balancer_arn == null || contains(keys(var.vpc_links), route.http.vpc_link) && can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/(app|net)/.+$", route.http.load_balancer_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.sqs == null || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", route.sqs.queue_arn)) && endswith(route.sqs.queue_arn, ".fifo") == (route.sqs.message_group_id != null), false)])
    error_message = "routes[*].sqs.queue_arn must be the ARN of a queue. A FIFO queue needs message_group_id, and other queues do not take it. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.sqs == null || can(regex("^arn:aws[a-z-]*:sqs:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,80}(\\.fifo)?$", route.sqs.queue_arn)) && endswith(route.sqs.queue_arn, ".fifo") == (route.sqs.message_group_id != null), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.step_functions == null || can(regex("^arn:aws[a-z-]*:states:[a-z0-9-]+:[0-9]{12}:stateMachine:[^ ]+$", route.step_functions.state_machine_arn)), false)])
    error_message = "routes[*].step_functions.state_machine_arn must be the ARN of a state machine. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.step_functions == null || can(regex("^arn:aws[a-z-]*:states:[a-z0-9-]+:[0-9]{12}:stateMachine:[^ ]+$", route.step_functions.state_machine_arn)), false)])}."
  }

  validation {
    condition     = alltrue(flatten([for route in values(var.routes) : [for target in [route.sqs, route.step_functions] : try(target == null || target.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-z-]+$", target.kms_key_arn)), false)]]))
    error_message = "routes[*].sqs.kms_key_arn and step_functions.kms_key_arn must be the ARN of a KMS key, not an alias. Wrong: ${join(", ", [for key, route in var.routes : key if !alltrue([for target in [route.sqs, route.step_functions] : try(target == null || target.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-z-]+$", target.kms_key_arn)), false)])])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.event_bus == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[^ ]+$", route.event_bus.arn)) && can(regex("^[^\"\\\\]{1,256}$", route.event_bus.source)) && !startswith(route.event_bus.source, "aws.") && can(regex("^[^\"\\\\]{1,128}$", route.event_bus.detail_type)), false)])
    error_message = "routes[*].event_bus needs the arn of an event bus, a source that does not start with aws., and a detail_type of at most 128 characters. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.event_bus == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[^ ]+$", route.event_bus.arn)) && can(regex("^[^\"\\\\]{1,256}$", route.event_bus.source)) && !startswith(route.event_bus.source, "aws.") && can(regex("^[^\"\\\\]{1,128}$", route.event_bus.detail_type)), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.aws_service == null || can(regex("^[a-z0-9.-]+$", route.aws_service.service)) && (route.aws_service.action != null) != (route.aws_service.path != null) && contains(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD"], route.aws_service.method), false)])
    error_message = "routes[*].aws_service needs service, such as dynamodb, exactly one of action and path, and a method of GET, POST, PUT, PATCH, DELETE or HEAD. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.aws_service == null || can(regex("^[a-z0-9.-]+$", route.aws_service.service)) && (route.aws_service.action != null) != (route.aws_service.path != null) && contains(["GET", "POST", "PUT", "PATCH", "DELETE", "HEAD"], route.aws_service.method), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(route.aws_service == null || length(route.aws_service.actions) > 0 && length(route.aws_service.resources) > 0 && alltrue([for action in route.aws_service.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && alltrue([for resource in route.aws_service.resources : resource != "*"]), false)])
    error_message = "routes[*].aws_service.actions and resources say what the role may do: exact IAM actions, such as dynamodb:PutItem, and ARNs, not *. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.aws_service == null || length(route.aws_service.actions) > 0 && length(route.aws_service.resources) > 0 && alltrue([for action in route.aws_service.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && alltrue([for resource in route.aws_service.resources : resource != "*"]), false)])}."
  }

  validation {
    condition     = alltrue([for route in values(var.routes) : try(alltrue([for status in concat(route.mock == null ? [] : [route.mock.status], route.aws_service == null ? [] : [for response in values(route.aws_service.responses) : response.status]) : status >= 200 && status <= 599 && floor(status) == status]), false)])
    error_message = "routes[*].mock.status and aws_service.responses[*].status must be whole numbers from 200 to 599. Wrong: ${join(", ", [for key, route in var.routes : key if !try(alltrue([for status in concat(route.mock == null ? [] : [route.mock.status], route.aws_service == null ? [] : [for response in values(route.aws_service.responses) : response.status]) : status >= 200 && status <= 599 && floor(status) == status]), false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(route.throttling == null || route.throttling.rate >= 1 && route.throttling.burst >= 1 && floor(route.throttling.burst) == route.throttling.burst, false)])
    error_message = "routes[*].throttling needs rate and burst, both 1 or more, and burst a whole number. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.throttling == null || route.throttling.rate >= 1 && route.throttling.burst >= 1 && floor(route.throttling.burst) == route.throttling.burst, false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(route.cache_seconds == null || var.cache != null && !route.stream && route.cache_seconds >= 1 && route.cache_seconds <= 3600 && floor(route.cache_seconds) == route.cache_seconds, false)])
    error_message = "routes[*].cache_seconds must be a whole number from 1 to 3600. It needs cache, which AWS charges for each hour, and does not work with stream. Wrong: ${join(", ", [for key, route in var.routes : key if !try(route.cache_seconds == null || var.cache != null && !route.stream && route.cache_seconds >= 1 && route.cache_seconds <= 3600 && floor(route.cache_seconds) == route.cache_seconds, false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(alltrue([for value in concat(route.http == null ? [] : values(route.http.headers), route.aws_service == null ? [] : values(route.aws_service.headers)) : can(regex("^('[^']*'|(method\\.request|context|stageVariables)\\..+)$", value))]), false)])
    error_message = "routes[*].http.headers and aws_service.headers need a fixed text in single quotes, such as \"'shop'\", or a value that starts with method.request., context. or stageVariables. Wrong: ${join(", ", [for key, route in var.routes : key if !try(alltrue([for value in concat(route.http == null ? [] : values(route.http.headers), route.aws_service == null ? [] : values(route.aws_service.headers)) : can(regex("^('[^']*'|(method\\.request|context|stageVariables)\\..+)$", value))]), false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(length(setsubtract([for name in regexall("(?:^|[^$])\\{([^}]+)\\}", route.http != null ? route.http.url : try(coalesce(route.aws_service.path), "")) : name[0]], [for name in regexall("\\{([^}+]+)\\+?\\}", key) : name[0]])) == 0, false)])
    error_message = "routes[*].http.url and aws_service.path may use only the {names} of the path of the route. Wrong: ${join(", ", [for key, route in var.routes : key if !try(length(setsubtract([for name in regexall("(?:^|[^$])\\{([^}]+)\\}", route.http != null ? route.http.url : try(coalesce(route.aws_service.path), "")) : name[0]], [for name in regexall("\\{([^}+]+)\\+?\\}", key) : name[0]])) == 0, false)])}."
  }

  validation {
    condition     = alltrue([for key, route in var.routes : try(length(distinct(regexall("\\{[^}]+\\}", key))) == length(regexall("\\{[^}]+\\}", key)), false)])
    error_message = "routes may use each {name} only once in a path. Wrong: ${join(", ", [for key, route in var.routes : key if !try(length(distinct(regexall("\\{[^}]+\\}", key))) == length(regexall("\\{[^}]+\\}", key)), false)])}."
  }

  validation {
    condition     = try(length(distinct([for place in flatten([for key in keys(var.routes) : [for index, part in split("/", split(" ", key)[1]) : "${join("/", slice(split("/", split(" ", key)[1]), 0, index))} ${part}" if startswith(part, "{") && !endswith(part, "+}")]]) : split(" ", place)[0]])) == length(distinct(flatten([for key in keys(var.routes) : [for index, part in split("/", split(" ", key)[1]) : "${join("/", slice(split("/", split(" ", key)[1]), 0, index))} ${part}" if startswith(part, "{") && !endswith(part, "+}")]]))), true)
    error_message = "routes must use the same {name} at the same place of a path, such as /orders/{id} and /orders/{id}/items."
  }
}

variable "openapi" {
  description = "Your own OpenAPI document as JSON or YAML text, such as file(\"openapi.yaml\"), in place of routes. It holds the x-amazon-apigateway extensions, authorizers, models and CORS itself. functions still gives the permission to call Lambda."
  type        = string
  default     = null

  validation {
    condition     = var.openapi == null ? true : can(length(yamldecode(var.openapi).paths)) && (can(yamldecode(var.openapi).openapi) || can(yamldecode(var.openapi).swagger))
    error_message = "openapi must be a JSON or YAML document with openapi or swagger, and paths."
  }

  validation {
    condition     = var.openapi == null ? true : !can(yamldecode(var.openapi)["x-amazon-apigateway-policy"])
    error_message = "openapi must not have x-amazon-apigateway-policy: it could not be removed later. Use access."
  }

  validation {
    condition     = var.openapi == null ? true : length(var.authorizers) == 0 && length(var.models) == 0 && length(var.vpc_links) == 0 && var.cors == null
    error_message = "With openapi, leave out authorizers, models, vpc_links and cors: the document has them."
  }
}

variable "functions" {
  description = "Lambda functions of the routes and authorizers: your label to { arn, create_permission = true }. The ARN may end with an alias or version. The module lets only this API call them. Set create_permission = false for a function of another account, which must add the permission itself."
  type = map(object({
    arn               = string
    create_permission = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, function in var.functions : can(regex("^[A-Za-z0-9_-]{1,40}$", label)) && try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", function.arn)), false)])
    error_message = "functions needs labels of at most 40 letters, digits, _ and -, each with the ARN of a Lambda function, alias or version. Wrong: ${join(", ", [for label, function in var.functions : label if !(can(regex("^[A-Za-z0-9_-]{1,40}$", label)) && try(can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", function.arn)), false))])}."
  }
}

variable "authorizers" {
  description = "Who checks the callers: your label to one of jwt (tokens of any OpenID Connect provider, also Cognito), cognito (all app clients of user pools) and lambda (your own code). jwt.issuers is a list of { issuer, audiences, claims }, and claims is a claim to its value, or null to only require it. lambda.function is a key of functions, sources are such as header.Authorization or querystring.token, and cache_seconds keeps the answer for all routes with the same token, 0 (default) for none."
  type = map(object({
    jwt = optional(object({
      issuers = list(object({
        issuer    = string
        audiences = list(string)
        claims    = optional(map(string), {})
      }))
      algorithms = optional(list(string), ["RS256"])
      header     = optional(string, "Authorization")
    }), null)
    cognito = optional(object({
      user_pool_arns = list(string)
      header         = optional(string, "Authorization")
    }), null)
    lambda = optional(object({
      function      = string
      sources       = optional(list(string), ["header.Authorization"])
      cache_seconds = optional(number, 0)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, authorizer in var.authorizers : can(regex("^[A-Za-z0-9_-]{1,128}$", label)) && !contains(["none", "iam", "api_key"], label) && try(length([for kind in [authorizer.jwt, authorizer.cognito, authorizer.lambda] : true if kind != null]) == 1, false)])
    error_message = "Each authorizer needs exactly one of jwt, cognito and lambda, and a label of letters, digits, _ and - that is not none, iam or api_key. Got ${join(", ", keys(var.authorizers))}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.jwt == null || length(authorizer.jwt.issuers) >= 1 && length(authorizer.jwt.issuers) <= 10 && alltrue([for issuer in authorizer.jwt.issuers : can(regex("^https://[^?# ]+$", issuer.issuer)) && length(issuer.audiences) >= 1 && length(issuer.audiences) <= 100 && length(issuer.claims) <= 10 && length(setintersection(keys(issuer.claims), ["iss", "aud", "exp", "nbf", "iat", "scope", "scp"])) == 0]), false)])
    error_message = "authorizers[*].jwt needs 1 to 10 issuers, each with an https:// address without ? and #, 1 to 100 audiences and at most 10 claims, not iss, aud, exp, nbf, iat, scope or scp. Wrong: ${join(", ", [for label, authorizer in var.authorizers : label if !try(authorizer.jwt == null || length(authorizer.jwt.issuers) >= 1 && length(authorizer.jwt.issuers) <= 10 && alltrue([for issuer in authorizer.jwt.issuers : can(regex("^https://[^?# ]+$", issuer.issuer)) && length(issuer.audiences) >= 1 && length(issuer.audiences) <= 100 && length(issuer.claims) <= 10 && length(setintersection(keys(issuer.claims), ["iss", "aud", "exp", "nbf", "iat", "scope", "scp"])) == 0]), false)])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.jwt == null || length(authorizer.jwt.algorithms) >= 1 && length(setsubtract(authorizer.jwt.algorithms, ["RS256", "RS384", "RS512", "ES256", "ES384", "ES512"])) == 0, false)])
    error_message = "authorizers[*].jwt.algorithms must be of RS256, RS384, RS512, ES256, ES384 and ES512. Wrong: ${join(", ", [for label, authorizer in var.authorizers : label if !try(authorizer.jwt == null || length(authorizer.jwt.algorithms) >= 1 && length(setsubtract(authorizer.jwt.algorithms, ["RS256", "RS384", "RS512", "ES256", "ES384", "ES512"])) == 0, false)])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.cognito == null || length(authorizer.cognito.user_pool_arns) >= 1 && alltrue([for arn in authorizer.cognito.user_pool_arns : can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/[A-Za-z0-9_-]+$", arn))]), false)])
    error_message = "authorizers[*].cognito.user_pool_arns needs at least one ARN of a Cognito user pool. Wrong: ${join(", ", [for label, authorizer in var.authorizers : label if !try(authorizer.cognito == null || length(authorizer.cognito.user_pool_arns) >= 1 && alltrue([for arn in authorizer.cognito.user_pool_arns : can(regex("^arn:aws[a-z-]*:cognito-idp:[a-z0-9-]+:[0-9]{12}:userpool/[A-Za-z0-9_-]+$", arn))]), false)])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.lambda == null || contains(keys(var.functions), authorizer.lambda.function), false)])
    error_message = "authorizers[*].lambda.function must be a key of functions (${join(", ", keys(var.functions))}). Wrong: ${join(", ", [for label, authorizer in var.authorizers : label if !try(authorizer.lambda == null || contains(keys(var.functions), authorizer.lambda.function), false)])}."
  }

  validation {
    condition     = alltrue([for authorizer in values(var.authorizers) : try(authorizer.lambda == null || authorizer.lambda.cache_seconds >= 0 && authorizer.lambda.cache_seconds <= 3600 && floor(authorizer.lambda.cache_seconds) == authorizer.lambda.cache_seconds && (length(authorizer.lambda.sources) > 0 || authorizer.lambda.cache_seconds == 0) && alltrue([for source in authorizer.lambda.sources : can(regex("^(header|querystring|context|stageVariables)\\.[^ ,]+$", source))]), false)])
    error_message = "authorizers[*].lambda.cache_seconds must be a whole number from 0 to 3600, and sources must be header.<name>, querystring.<name>, context.<name> or stageVariables.<name>. Without sources the cache must be off. Wrong: ${join(", ", [for label, authorizer in var.authorizers : label if !try(authorizer.lambda == null || authorizer.lambda.cache_seconds >= 0 && authorizer.lambda.cache_seconds <= 3600 && floor(authorizer.lambda.cache_seconds) == authorizer.lambda.cache_seconds && (length(authorizer.lambda.sources) > 0 || authorizer.lambda.cache_seconds == 0) && alltrue([for source in authorizer.lambda.sources : can(regex("^(header|querystring|context|stageVariables)\\.[^ ,]+$", source))]), false)])}."
  }
}

variable "models" {
  description = "JSON schemas (draft 4) that check a request body, with any content type, before it reaches your code: a name of letters and digits to the schema as JSON text. Name one in body_model of a route."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name, schema in var.models : can(regex("^[A-Za-z0-9]+$", name)) && can(keys(jsondecode(schema)))])
    error_message = "models needs names of letters and digits, each with a JSON schema as text. Wrong: ${join(", ", [for name, schema in var.models : name if !(can(regex("^[A-Za-z0-9]+$", name)) && can(keys(jsondecode(schema))))])}."
  }
}

variable "vpc_links" {
  description = "Ways into your VPC (VPC link V2): your label to { subnet_ids, security_group_ids } to make one, or { existing = { id } } to use one that exists. Name it in http.vpc_link of a route. AWS cannot change a link, so new subnets or groups make a new one."
  type = map(object({
    existing           = optional(object({ id = string }), null)
    subnet_ids         = optional(list(string), [])
    security_group_ids = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, link in var.vpc_links : can(regex("^[A-Za-z0-9_-]{1,40}$", label)) && try((link.existing != null) ? length(link.subnet_ids) == 0 && length(link.security_group_ids) == 0 : length(link.subnet_ids) >= 2 && length(link.security_group_ids) >= 1, false)])
    error_message = "Each entry of vpc_links needs at least two subnet_ids and one of security_group_ids, or only existing. Got ${join(", ", keys(var.vpc_links))}."
  }

  validation {
    condition     = alltrue([for link in values(var.vpc_links) : try(alltrue([for id in link.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]) && alltrue([for id in link.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]) && (link.existing == null || can(regex("^[a-z0-9]+$", link.existing.id))), false)])
    error_message = "vpc_links takes IDs of subnets (subnet-...), of security groups (sg-...) and of a VPC link."
  }
}

variable "cors" {
  description = "Lets web pages of other addresses call the API. Off by default. The module answers the OPTIONS requests of every path of routes and adds the header to its own answers and errors. A Lambda function or HTTP backend must send Access-Control-Allow-Origin itself."
  type = object({
    allow_origins     = list(string)
    allow_headers     = optional(list(string), ["Authorization", "Content-Type", "X-Api-Key"])
    allow_credentials = optional(bool, false)
    max_age_seconds   = optional(number, 3600)
  })
  default = null

  validation {
    condition     = var.cors == null ? true : length(var.cors.allow_origins) > 0 && alltrue([for origin in var.cors.allow_origins : can(regex("^(\\*|https?://[A-Za-z0-9.:-]+)$", origin))]) && (!contains(var.cors.allow_origins, "*") || length(var.cors.allow_origins) == 1)
    error_message = "cors.allow_origins must be [\"*\"] or addresses such as https://app.example.com, without a path. Got ${try(join(", ", var.cors.allow_origins), "null")}."
  }

  validation {
    condition     = var.cors == null ? true : !(var.cors.allow_credentials && contains(var.cors.allow_origins, "*"))
    error_message = "cors.allow_credentials does not work with the origin *. Name the origins."
  }

  validation {
    condition     = var.cors == null ? true : alltrue([for header in var.cors.allow_headers : can(regex("^[A-Za-z0-9_*-]+$", header))]) && var.cors.max_age_seconds >= 0 && var.cors.max_age_seconds <= 86400
    error_message = "cors.allow_headers must be names of headers, and max_age_seconds must be 0 to 86400."
  }
}

variable "gateway_responses" {
  description = "Own answers for errors of API Gateway itself: type, such as UNAUTHORIZED or DEFAULT_5XX, to { status, headers, template }. headers is a name to a value in single quotes, such as \"'60'\". Without template the caller gets {\"message\": ...}."
  type = map(object({
    status   = optional(number, null)
    headers  = optional(map(string), {})
    template = optional(string, "{\"message\":$context.error.messageString}")
  }))
  default  = {}
  nullable = false

  validation {
    condition = length(setsubtract(keys(var.gateway_responses), [
      "ACCESS_DENIED", "API_CONFIGURATION_ERROR", "AUTHORIZER_CONFIGURATION_ERROR", "AUTHORIZER_FAILURE", "BAD_REQUEST_BODY", "BAD_REQUEST_PARAMETERS",
      "DEFAULT_4XX", "DEFAULT_5XX", "EXPIRED_TOKEN", "INTEGRATION_FAILURE", "INTEGRATION_TIMEOUT", "INVALID_API_KEY", "INVALID_SIGNATURE",
      "MISSING_AUTHENTICATION_TOKEN", "QUOTA_EXCEEDED", "RESOURCE_NOT_FOUND", "THROTTLED", "UNAUTHORIZED", "UNSUPPORTED_MEDIA_TYPE", "WAF_FILTERED",
    ])) == 0
    error_message = "gateway_responses has a type that AWS does not know or cannot change. Got ${join(", ", keys(var.gateway_responses))}."
  }

  validation {
    condition     = alltrue([for response in values(var.gateway_responses) : try(response.status == null || response.status >= 200 && response.status <= 599 && floor(response.status) == response.status, false)])
    error_message = "gateway_responses[*].status must be a whole number from 200 to 599."
  }

  validation {
    condition     = alltrue([for response in values(var.gateway_responses) : try(alltrue([for value in values(response.headers) : can(regex("^('[^']*'|(method\\.request|context|stageVariables)\\..+)$", value))]), false)])
    error_message = "gateway_responses[*].headers need a fixed text in single quotes, such as \"'60'\", or a value that starts with method.request., context. or stageVariables."
  }
}

variable "endpoint" {
  description = "Where the API is reached. type: PRIVATE (default) is reached only from vpc_endpoints, which is your label to the ID of an interface endpoint for execute-api. REGIONAL and EDGE are open to the internet. security_policy null takes TLS 1.2 and 1.3 with the strongest ciphers. strict refuses requests whose Host header is not the one of the TLS connection."
  type = object({
    type            = optional(string, "PRIVATE")
    vpc_endpoints   = optional(map(string), {})
    ip_address_type = optional(string, "dualstack")
    security_policy = optional(string, null)
    strict          = optional(bool, true)
  })
  nullable = false

  validation {
    condition     = contains(["REGIONAL", "EDGE", "PRIVATE"], var.endpoint.type)
    error_message = "endpoint.type must be REGIONAL, EDGE or PRIVATE. Got \"${var.endpoint.type}\"."
  }

  validation {
    condition     = (var.endpoint.type == "PRIVATE") == (length(var.endpoint.vpc_endpoints) > 0) && alltrue([for id in values(var.endpoint.vpc_endpoints) : can(regex("^vpce-[0-9a-f]+$", id))])
    error_message = "endpoint.vpc_endpoints needs at least one VPC endpoint ID (vpce-...) with type PRIVATE, the default, and must be empty with other types. For an API on the internet set type = \"REGIONAL\". Got type ${var.endpoint.type} and ${length(var.endpoint.vpc_endpoints)} entries."
  }

  validation {
    condition     = contains(["ipv4", "dualstack"], var.endpoint.ip_address_type) && (var.endpoint.type != "PRIVATE" || var.endpoint.ip_address_type == "dualstack")
    error_message = "endpoint.ip_address_type must be ipv4 or dualstack, and PRIVATE takes only dualstack. Got \"${var.endpoint.ip_address_type}\"."
  }

  validation {
    condition = var.endpoint.security_policy == null ? true : contains(var.endpoint.type == "EDGE" ? ["SecurityPolicy_TLS13_2025_EDGE", "SecurityPolicy_TLS12_PFS_2025_EDGE", "SecurityPolicy_TLS12_2018_EDGE"] : [
      "SecurityPolicy_TLS13_1_3_2025_09", "SecurityPolicy_TLS13_1_3_FIPS_2025_09", "SecurityPolicy_TLS13_1_2_FIPS_PFS_PQ_2025_09", "SecurityPolicy_TLS13_1_2_PFS_PQ_2025_09",
      "SecurityPolicy_TLS13_1_2_PQ_2025_09", "SecurityPolicy_TLS13_1_2_2021_06",
    ], var.endpoint.security_policy)
    error_message = "endpoint.security_policy \"${coalesce(var.endpoint.security_policy, "null")}\" does not exist for type ${var.endpoint.type}, or allows TLS 1.0. See the README."
  }
}

variable "access" {
  description = "Limits who may call the API, with a resource policy. principals are other accounts by ID, or their roles and users by ARN, for routes with iam. A role of your own account in principals needs no permission of its own any more. organization_ids does the same for all other accounts of these organizations. ip_ranges lets only these addresses in. vpc_endpoint_ids are endpoints of other accounts for a PRIVATE API. policy = { json } replaces all of it with your own policy, with execute-api:/* as the resource."
  type = object({
    principals       = optional(list(string), [])
    organization_ids = optional(list(string), [])
    ip_ranges        = optional(list(string), [])
    vpc_endpoint_ids = optional(list(string), [])
    policy           = optional(object({ json = string }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for principal in var.access.principals : can(regex("^([0-9]{12}|arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+|user/.+))$", principal)) && !can(regex("[*]", principal))])
    error_message = "access.principals must be account IDs or ARNs of roles, users or root, without *. Got ${join(", ", var.access.principals)}."
  }

  validation {
    condition     = alltrue([for id in var.access.organization_ids : can(regex("^o-[a-z0-9]{10,32}$", id))])
    error_message = "access.organization_ids must be IDs of organizations, such as o-a1b2c3d4e5. Got ${join(", ", var.access.organization_ids)}."
  }

  validation {
    condition     = alltrue([for range in var.access.ip_ranges : can(cidrhost(range, 0))])
    error_message = "access.ip_ranges must be CIDR ranges, such as 203.0.113.0/24 or 2001:db8::/32. Got ${join(", ", var.access.ip_ranges)}."
  }

  validation {
    condition     = length(var.access.vpc_endpoint_ids) == 0 || var.endpoint.type == "PRIVATE" && alltrue([for id in var.access.vpc_endpoint_ids : can(regex("^vpce-[0-9a-f]+$", id))])
    error_message = "access.vpc_endpoint_ids takes IDs such as vpce-0123456789abcdef0 and works only with endpoint.type = \"PRIVATE\"."
  }

  validation {
    condition     = var.access.policy == null ? true : can(jsondecode(var.access.policy.json).Statement) && length(var.access.principals) + length(var.access.ip_ranges) + length(var.access.vpc_endpoint_ids) + length(var.access.organization_ids) == 0
    error_message = "access.policy.json must be a JSON policy, and the other fields of access must be left out."
  }
}

variable "domain" {
  description = "Own address of the API. certificate_arn is an ACM certificate in the Region of the API, with EDGE in us-east-1. base_path puts the API below one path segment, so that several APIs share a domain. rules send requests by path or header, with priority 1 to 1000000, the lowest first. The address of AWS goes off, unless keep_default_endpoint = true. mutual_tls asks clients for a certificate. other_routing_rules lets other calls add rules to this domain. create = false uses a domain that another call made, and then a private domain needs id. The module makes no DNS record: use the outputs domain_target and domain_zone_id."
  type = object({
    name                      = string
    create                    = optional(bool, true)
    id                        = optional(string, null)
    certificate_arn           = optional(string, null)
    ownership_certificate_arn = optional(string, null)
    base_path                 = optional(string, null)
    keep_default_endpoint     = optional(bool, false)
    other_routing_rules       = optional(bool, false)
    rules = optional(map(object({
      priority        = number
      base_path       = optional(string, null)
      headers         = optional(map(string), {})
      strip_base_path = optional(bool, true)
    })), {})
    mutual_tls = optional(object({
      truststore_uri     = string
      truststore_version = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.domain == null ? true : can(regex("^(\\*\\.)?([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z]{2,}$", var.domain.name)) && !(startswith(var.domain.name, "*") && var.endpoint.type == "PRIVATE")
    error_message = "domain.name must be a name such as api.example.com in lowercase. PRIVATE takes no *. Got \"${try(var.domain.name, "null")}\"."
  }

  validation {
    condition     = var.domain == null ? true : var.domain.create ? can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.domain.certificate_arn)) && var.domain.id == null : var.domain.certificate_arn == null && var.domain.ownership_certificate_arn == null && var.domain.mutual_tls == null && !var.domain.other_routing_rules
    error_message = "domain needs certificate_arn, the ARN of an ACM certificate, and no id. With create = false, leave out certificate_arn, ownership_certificate_arn, mutual_tls and other_routing_rules."
  }

  validation {
    condition     = var.domain == null ? true : var.domain.create || (var.endpoint.type == "PRIVATE") == (var.domain.id != null)
    error_message = "domain.id is needed for an existing domain of a PRIVATE API, and only then."
  }

  validation {
    condition     = try(var.domain.ownership_certificate_arn, null) == null || can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.domain.ownership_certificate_arn))
    error_message = "domain.ownership_certificate_arn must be the ARN of an ACM certificate."
  }

  validation {
    condition     = try(var.domain.base_path, null) == null || can(regex("^[A-Za-z0-9$_.+!*'()-]*$", var.domain.base_path))
    error_message = "domain.base_path must be one path segment without /, or empty for the root. For more segments use rules. Got \"${try(coalesce(var.domain.base_path, "null"), "null")}\"."
  }

  validation {
    condition     = length(try(var.domain.rules, {})) == 0 || var.endpoint.type != "PRIVATE"
    error_message = "domain.rules do not work with a PRIVATE API, because the Terraform provider cannot name a private domain there. Use base_path."
  }

  validation {
    condition     = alltrue([for rule in values(try(var.domain.rules, {})) : try((rule.base_path != null || length(rule.headers) > 0) && length(rule.headers) <= 2 && rule.priority >= 1 && rule.priority <= 1000000 && floor(rule.priority) == rule.priority, false)]) && length(distinct([for rule in values(try(var.domain.rules, {})) : try(rule.priority, null)])) == length(try(var.domain.rules, {}))
    error_message = "domain.rules need a base_path, one or two headers, or both, and each its own whole priority from 1 to 1000000."
  }

  validation {
    condition     = alltrue([for rule in values(try(var.domain.rules, {})) : try((rule.base_path == null || can(regex("^[A-Za-z0-9$_.+!*'()][A-Za-z0-9$_.+!*'()/-]{0,126}$", rule.base_path))) && alltrue([for header, value in rule.headers : length(header) < 40 && length(value) < 128 && can(regex("^[A-Za-z0-9?!#$%&'.^_`|~-]+$", header)) && can(regex("^[A-Za-z0-9*?!#$%&'.^_`|~-]+$", value))]), false)])
    error_message = "domain.rules[*].base_path must have at most 127 characters without a / at the start, and headers names below 40 and values below 128 characters, without spaces, commas and slashes."
  }

  validation {
    condition     = alltrue(flatten([for rule in values(try(var.domain.rules, {})) : [for header, value in rule.headers : !can(regex("(?i)^(access-control-.*|apigw-.*|x-amz-.*|x-amzn-.*|authorization|connection|content-encoding|content-length|content-location|forwarded|keep-alive|origin|proxy-authenticate|proxy-authorization|te|trailers|transfer-encoding|upgrade|x-apigw-api-id|x-forwarded-(for|host|proto)|x-restapi|via)$", header)) && can(regex("^(\\*|\\*?[^*]+\\*?)$", value))]]))
    error_message = "domain.rules[*].headers cannot use a header that AWS keeps, such as Authorization, Origin or x-amz-*, and a value can have * only at its start and end."
  }

  validation {
    condition     = try(var.domain.mutual_tls, null) == null || var.endpoint.type == "REGIONAL" && can(regex("^s3://[a-z0-9.-]+/.+$", var.domain.mutual_tls.truststore_uri))
    error_message = "domain.mutual_tls works only with endpoint.type = \"REGIONAL\" and needs truststore_uri such as s3://bucket/truststore.pem."
  }

  validation {
    condition     = try(var.domain.mutual_tls, null) == null || !var.domain.keep_default_endpoint
    error_message = "domain.mutual_tls does not work with keep_default_endpoint = true, because callers would go around the certificate check."
  }
}

variable "stage_name" {
  description = "Name of the one stage, a part of the address that AWS made. A change makes the stage again."
  type        = string
  default     = "live"
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,128}$", var.stage_name))
    error_message = "stage_name must have 1 to 128 letters, digits, _ and -. Got \"${var.stage_name}\"."
  }
}

variable "stage_variables" {
  description = "Values that mapping templates and URLs can use as stageVariables.<name>. Never put a secret here."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.stage_variables) <= 100 && alltrue([for key, value in var.stage_variables : can(regex("^[A-Za-z0-9_]{1,64}$", key)) && can(regex("^[A-Za-z0-9._~:/?#&=,-]{1,512}$", value))])
    error_message = "stage_variables takes at most 100 entries, names of letters, digits and _, and values of at most 512 letters, digits and -._~:/?#&=,."
  }
}

variable "canary" {
  description = "Sends a part of the requests to a new version of the API. Off by default. First note the output version, then set stable_version to it together with your change. All other requests stay on that version. Remove canary to publish the change to everybody."
  type = object({
    percent_traffic = number
    stable_version  = string
    variables       = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.canary == null ? true : var.canary.percent_traffic >= 0 && var.canary.percent_traffic <= 100 && can(regex("^[0-9a-f]{40}$", var.canary.stable_version))
    error_message = "canary.percent_traffic must be 0 to 100, and stable_version must be the output version of 40 characters from before your change."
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
    error_message = "throttling.rate and throttling.burst must be 1 or more, and burst a whole number. Got ${try("${var.throttling.rate} and ${var.throttling.burst}", "null")}."
  }
}

variable "cache" {
  description = "Memory in GB that keeps answers, so that your code is called less often. Null (default) is off, because AWS charges for each hour. It works only for routes with cache_seconds, and not with openapi."
  type = object({
    size = optional(string, "0.5")
  })
  default = null

  validation {
    condition     = var.cache == null ? true : contains(["0.5", "1.6", "6.1", "13.5", "28.4", "58.2", "118", "237"], var.cache.size)
    error_message = "cache.size must be 0.5, 1.6, 6.1, 13.5, 28.4, 58.2, 118 or 237. Got \"${try(var.cache.size, "null")}\"."
  }
}

variable "usage_plans" {
  description = "Limits for each customer with an API key: your label to { description, rate, burst, quota = { limit, period = DAY, WEEK or MONTH, offset = 0 }, api_key_ids }. api_key_ids is your label to the ID of a key that you made by hand, never its value. Set api_key_required in the routes. API keys count customers, they are no sign-in."
  type = map(object({
    description = optional(string, null)
    rate        = optional(number, null)
    burst       = optional(number, null)
    quota = optional(object({
      limit  = number
      period = string
      offset = optional(number, 0)
    }), null)
    api_key_ids = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, plan in var.usage_plans : can(regex("^[A-Za-z0-9_-]{1,60}$", label)) && try((plan.rate == null) == (plan.burst == null) && (plan.rate == null || plan.rate >= 1 && plan.burst >= 1 && floor(plan.burst) == plan.burst), false)])
    error_message = "usage_plans needs labels of letters, digits, _ and -, and rate together with burst, both 1 or more. Got ${join(", ", keys(var.usage_plans))}."
  }

  validation {
    condition     = alltrue([for plan in values(var.usage_plans) : try(plan.quota == null || contains(["DAY", "WEEK", "MONTH"], plan.quota.period) && plan.quota.limit >= 1 && plan.quota.offset >= 0 && plan.quota.offset <= (plan.quota.period == "DAY" ? 0 : plan.quota.period == "WEEK" ? 6 : 27), false)])
    error_message = "usage_plans[*].quota needs a limit of 1 or more and a period of DAY, WEEK or MONTH. offset is 0 with DAY, 0 to 6 with WEEK and 0 to 27 with MONTH."
  }

  validation {
    condition     = alltrue([for plan in values(var.usage_plans) : try(alltrue([for id in values(plan.api_key_ids) : can(regex("^[a-z0-9]{10}$", id))]), false)])
    error_message = "usage_plans[*].api_key_ids must be IDs of API keys, with 10 lowercase letters and digits. Do not put the value of a key here."
  }
}

variable "api_key_source" {
  description = "Where the API key comes from: HEADER reads x-api-key of the request, AUTHORIZER takes it from the answer of your Lambda authorizer."
  type        = string
  default     = "HEADER"
  nullable    = false

  validation {
    condition     = contains(["HEADER", "AUTHORIZER"], var.api_key_source)
    error_message = "api_key_source must be HEADER or AUTHORIZER. Got \"${var.api_key_source}\"."
  }
}

variable "binary_media_types" {
  description = "Content types that API Gateway passes on as files and not as text, such as image/png or */*. A list that is not empty cannot be made empty again by Terraform: see the README."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for type in var.binary_media_types : can(regex("^[A-Za-z0-9*.+-]+/[A-Za-z0-9*.+-]+$", type))])
    error_message = "binary_media_types must be content types such as image/png. Got ${join(", ", var.binary_media_types)}."
  }
}

variable "compress_above_bytes" {
  description = "Compresses answers of at least this size in bytes, 0 to 10485760, for callers that accept it. Null (default) is off."
  type        = number
  default     = null

  validation {
    condition     = var.compress_above_bytes == null ? true : var.compress_above_bytes >= 0 && var.compress_above_bytes <= 10485760 && floor(var.compress_above_bytes) == var.compress_above_bytes
    error_message = "compress_above_bytes must be a whole number from 0 to 10485760. Got ${coalesce(var.compress_above_bytes, -1)}."
  }
}

variable "documentation" {
  description = "Publishes the descriptions of the API as documentation: { version, description }. Off by default. Set a new version each time the descriptions change, because AWS keeps a copy of that moment."
  type = object({
    version     = string
    description = optional(string, null)
  })
  default = null

  validation {
    condition     = var.documentation == null ? true : can(regex("^[A-Za-z0-9._-]{1,64}$", var.documentation.version))
    error_message = "documentation.version must have 1 to 64 letters, digits, ., _ and -. Got \"${try(var.documentation.version, "null")}\"."
  }
}

variable "backend_certificate" {
  description = "Certificate that API Gateway shows to your HTTP backends, so that they accept only this API. existing = { arn } uses one of ACM, with your own CA. create = true lets API Gateway make one, which is signed by itself, ends after a year and must then be replaced."
  type = object({
    create   = optional(bool, false)
    existing = optional(object({ arn = string }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.backend_certificate.existing == null ? true : !var.backend_certificate.create && can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.backend_certificate.existing.arn))
    error_message = "backend_certificate.existing.arn must be the ARN of an ACM certificate, and create must be left out."
  }
}

variable "web_acl" {
  description = "Protects the API with a Regional web ACL of AWS WAF that exists: { arn }. Null (default) is off."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.web_acl == null ? true : can(regex("^arn:aws[a-z-]*:wafv2:[a-z0-9-]+:[0-9]{12}:regional/webacl/[^/]+/[^/]+$", var.web_acl.arn))
    error_message = "web_acl.arn must be the ARN of a Regional web ACL of WAFv2, also with EDGE. Got \"${try(var.web_acl.arn, "null")}\"."
  }
}

variable "xray_tracing" {
  description = "Records the way of requests through your services with AWS X-Ray. Off by default, because AWS charges for each trace."
  type        = bool
  default     = false
  nullable    = false
}

variable "detailed_metrics" {
  description = "Metrics for each route and not only for the whole API. Off by default, because AWS charges for each metric."
  type        = bool
  default     = false
  nullable    = false
}

variable "role" {
  description = "Your own role with which API Gateway calls SQS, Step Functions, EventBridge and other AWS services. Null (default) lets the module make one when a route needs it, with only these permissions."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role."
  }
}

variable "managed_policy_arns" {
  description = "More IAM policies for the role that the module makes."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.managed_policy_arns) == 0 || var.role == null && alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies, and does not work with your own role."
  }
}

variable "permissions_boundary_arn" {
  description = "Policy that limits the role that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : var.role == null && can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy, and does not work with your own role. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the log groups: customer_key uses kms_key_arn, aws_key uses a key that AWS owns."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your key for the log groups. Needed only when a log group is made and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not a key ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (local.makes_log_group && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when access_logs or execution_logs makes a log group and encryption is customer_key."
  }
}

variable "access_logs" {
  description = "One line for each request: who, what and the answer. Off by default. It goes to a log group with retention_in_days, or to firehose = { arn }, a stream named amazon-apigateway-*. format null takes JSON with the useful fields. A log group needs account-settings/api-gateway first."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    format            = optional(string, null)
    firehose          = optional(object({ arn = string }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.access_logs.retention_in_days)
    error_message = "access_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 7, 30, 90 or 365, or 0 for no end. Got ${var.access_logs.retention_in_days}."
  }

  validation {
    condition     = var.access_logs.format == null ? true : can(regex("\\$context\\.(requestId|extendedRequestId)", var.access_logs.format)) && length(var.access_logs.format) <= 3072
    error_message = "access_logs.format must contain $context.requestId or $context.extendedRequestId and have at most 3072 characters."
  }

  validation {
    condition     = var.access_logs.firehose == null ? true : can(regex("^arn:aws[a-z-]*:firehose:[a-z0-9-]+:[0-9]{12}:deliverystream/amazon-apigateway-.+$", var.access_logs.firehose.arn))
    error_message = "access_logs.firehose.arn must be the ARN of a Firehose stream whose name starts with amazon-apigateway-."
  }
}

variable "execution_logs" {
  description = "Every step of API Gateway for a request, to find errors. Off by default. level is ERROR or INFO. full_messages also writes the requests and answers, which can hold personal data: not for production. Needs account-settings/api-gateway first."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    level             = optional(string, "ERROR")
    full_messages     = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.execution_logs.retention_in_days)
    error_message = "execution_logs.retention_in_days must be a number of days that CloudWatch Logs allows, such as 3, 7, 30, 90 or 365, or 0 for no end. Got ${var.execution_logs.retention_in_days}."
  }

  validation {
    condition     = contains(["ERROR", "INFO"], var.execution_logs.level)
    error_message = "execution_logs.level must be ERROR or INFO. Got \"${var.execution_logs.level}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Keys: server_errors and client_errors (part of all requests, default 0.05), latency and integration_latency (milliseconds that 90 percent of the requests stay below, default 2500 and 2000), and few_requests (requests each minute, only with a threshold). disabled skips single keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["server_errors", "client_errors", "latency", "integration_latency", "few_requests"])) == 0 && alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.disabled and thresholds take server_errors, client_errors, latency, integration_latency and few_requests, and thresholds must be greater than 0. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}
