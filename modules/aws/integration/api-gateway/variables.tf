variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.application)) > 0 && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]+$", var.application))
    error_message = "application is ${jsonencode(var.application)}. Allowed: a non-empty string of letters, digits, spaces and _ . : / = + - @ (the tag value character set; application reaches the Application and Name tags)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which names the API and prefixes every child name."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.name)) > 0 && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]+$", var.name))
    error_message = "name is ${jsonencode(var.name)}. Allowed: a non-empty string of letters, digits, spaces and _ . : / = + - @ (the tag value character set; name reaches the Name tag)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 128 (the API, authorizer and VPC link name limit; there is no truncation rule)."
  }
}

variable "tags" {
  description = "Caller tags merged under the mandatory tags (Application, Environment, Name, ManagedBy), which always win. At most 46 entries."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the access-log group (the only resource here that supports encryption at rest). Required. ARN form only, because the log-group child takes an ARN: no key ID, no alias, no AWS managed key. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, and in the caller's account and Region. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${var.kms_key_arn}\". Allowed: a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key-id> (36-character key ID or mrk-<32 hex>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "api" {
  description = "The API. protocol_type is HTTP (default) or WEBSOCKET and replaces the whole API when changed. route_selection_expression is required for WEBSOCKET and rejected for HTTP. cors is HTTP only."
  type = object({
    protocol_type                = optional(string, "HTTP")
    description                  = optional(string, null)
    version                      = optional(string, null)
    ip_address_type              = optional(string, "ipv4")
    disable_execute_api_endpoint = optional(bool, false)
    route_selection_expression   = optional(string, null)
    cors = optional(object({
      allow_credentials = optional(bool, false)
      allow_headers     = optional(list(string), [])
      allow_methods     = optional(list(string), [])
      allow_origins     = optional(list(string), [])
      expose_headers    = optional(list(string), [])
      max_age           = optional(number, null)
    }), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["HTTP", "WEBSOCKET"], var.api.protocol_type) && contains(["ipv4", "dualstack"], var.api.ip_address_type)
    error_message = "api.protocol_type is \"${var.api.protocol_type}\" and api.ip_address_type is \"${var.api.ip_address_type}\". Allowed: protocol_type HTTP or WEBSOCKET (REST is out of scope); ip_address_type ipv4 or dualstack."
  }

  validation {
    condition     = var.api.protocol_type != "WEBSOCKET" || var.api.cors == null
    error_message = "api.cors is set on a WEBSOCKET API. Allowed: cors only with protocol_type HTTP."
  }

  validation {
    condition     = var.api.protocol_type == "WEBSOCKET" ? var.api.route_selection_expression != null : var.api.route_selection_expression == null
    error_message = "api.route_selection_expression is ${var.api.route_selection_expression == null ? "null" : "\"${var.api.route_selection_expression}\""} with protocol_type \"${var.api.protocol_type}\". Allowed: required for WEBSOCKET (for example $request.body.action); null for HTTP."
  }

  validation {
    condition     = var.api.cors == null ? true : length(var.api.cors.allow_origins) > 0 && (var.api.cors.max_age == null ? true : var.api.cors.max_age >= 0)
    error_message = "api.cors needs a non-empty allow_origins and a max_age that is null or >= 0. Got allow_origins = ${jsonencode(try(var.api.cors.allow_origins, null))}, max_age = ${jsonencode(try(var.api.cors.max_age, null))}."
  }

  validation {
    condition     = (var.api.description == null ? true : length(var.api.description) <= 1024) && (var.api.version == null ? true : length(var.api.version) >= 1 && length(var.api.version) <= 64)
    error_message = "api.description must be at most 1024 characters and api.version 1 to 64 characters. Got description length ${var.api.description == null ? 0 : length(var.api.description)}, version length ${var.api.version == null ? 0 : length(var.api.version)}."
  }
}

variable "authorizers" {
  description = "Authorizers keyed by a stable key; each is named <application>-<environment>-<name>-<key>. Each entry sets exactly one of jwt (HTTP only) or lambda. lambda.invoke_arn is the function's invoke ARN; the module writes the aws_lambda_permission. On HTTP, lambda.payload_format_version defaults to 2.0 and result_ttl_in_seconds to 0 without identity_sources (caching needs an identity source) or 300 with them."
  type = map(object({
    jwt = optional(object({
      issuer          = string
      audience        = list(string)
      identity_source = optional(string, "$request.header.Authorization")
    }), null)
    lambda = optional(object({
      invoke_arn             = string
      payload_format_version = optional(string, null)
      simple_responses       = optional(bool, null)
      result_ttl_in_seconds  = optional(number, null)
      identity_sources       = optional(list(string), [])
      credentials_arn        = optional(string, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.authorizers) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))])
    error_message = "authorizers keys ${jsonencode([for key in keys(var.authorizers) : key if !can(regex("^[a-z][a-z0-9_]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,31}$."
  }

  validation {
    condition     = alltrue([for key in keys(var.authorizers) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 128])
    error_message = "Rendered authorizer names are too long: ${join(", ", [for key in keys(var.authorizers) : "${key} (${length("${var.application}-${var.environment}-${var.name}-${key}")})" if length("${var.application}-${var.environment}-${var.name}-${key}") > 128])}. Allowed: <application>-<environment>-<name>-<key> of at most 128 characters."
  }

  validation {
    condition     = alltrue([for a in values(var.authorizers) : (a.jwt == null) != (a.lambda == null)])
    error_message = "Authorizers without exactly one of jwt or lambda: ${join(", ", [for key, a in var.authorizers : key if(a.jwt == null) == (a.lambda == null)])}. Allowed: exactly one of jwt or lambda per entry."
  }

  validation {
    condition = var.api.protocol_type != "WEBSOCKET" || alltrue([
      for a in values(var.authorizers) : a.jwt == null && (a.lambda == null ? true : a.lambda.payload_format_version == null && a.lambda.simple_responses == null && a.lambda.result_ttl_in_seconds == null)
    ])
    error_message = "HTTP-only authorizer settings on a WEBSOCKET API: ${join(", ", [for key, a in var.authorizers : key if !(a.jwt == null && (a.lambda == null ? true : a.lambda.payload_format_version == null && a.lambda.simple_responses == null && a.lambda.result_ttl_in_seconds == null))])}. Allowed on WEBSOCKET: lambda authorizers without payload_format_version, simple_responses or result_ttl_in_seconds; no jwt."
  }

  validation {
    condition = alltrue([
      for a in values(var.authorizers) : a.jwt == null ? true : can(regex("^https://\\S+$", a.jwt.issuer)) && length(a.jwt.audience) >= 1 && length(a.jwt.audience) <= 50
    ])
    error_message = "Invalid jwt authorizers: ${join(", ", [for key, a in var.authorizers : "${key} (issuer = ${jsonencode(a.jwt.issuer)}, ${length(a.jwt.audience)} audiences)" if a.jwt == null ? false : !(can(regex("^https://\\S+$", a.jwt.issuer)) && length(a.jwt.audience) >= 1 && length(a.jwt.audience) <= 50)])}. Allowed: issuer starting with https:// and 1 to 50 audience entries (app client IDs)."
  }

  validation {
    condition = alltrue([
      for a in values(var.authorizers) : a.lambda == null ? true : can(regex("^arn:aws[a-z-]*:apigateway:[a-z0-9-]+:lambda:path/2015-03-31/functions/arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+/invocations$", a.lambda.invoke_arn))
    ])
    error_message = "Invalid lambda.invoke_arn: ${join(", ", [for key, a in var.authorizers : "${key} (${a.lambda.invoke_arn})" if a.lambda == null ? false : !can(regex("^arn:aws[a-z-]*:apigateway:[a-z0-9-]+:lambda:path/2015-03-31/functions/arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+/invocations$", a.lambda.invoke_arn))])}. Allowed: a Lambda invoke ARN arn:<partition>:apigateway:<region>:lambda:path/2015-03-31/functions/<function ARN>/invocations."
  }

  validation {
    condition = alltrue([
      for a in values(var.authorizers) : a.lambda == null ? true : (
        (a.lambda.payload_format_version == null ? true : contains(["1.0", "2.0"], a.lambda.payload_format_version))
        && (a.lambda.simple_responses == true ? coalesce(a.lambda.payload_format_version, "2.0") == "2.0" : true)
      )
    ])
    error_message = "Invalid lambda payload settings: ${join(", ", [for key, a in var.authorizers : "${key} (payload_format_version = ${jsonencode(a.lambda.payload_format_version)}, simple_responses = ${jsonencode(a.lambda.simple_responses)})" if a.lambda == null ? false : !((a.lambda.payload_format_version == null ? true : contains(["1.0", "2.0"], a.lambda.payload_format_version)) && (a.lambda.simple_responses == true ? coalesce(a.lambda.payload_format_version, "2.0") == "2.0" : true))])}. Allowed: payload_format_version 1.0 or 2.0 (default 2.0 on HTTP); simple_responses only with 2.0."
  }

  validation {
    condition = alltrue([
      for a in values(var.authorizers) : a.lambda == null ? true : (
        a.lambda.result_ttl_in_seconds == null ? true : a.lambda.result_ttl_in_seconds >= 0 && a.lambda.result_ttl_in_seconds <= 3600 && floor(a.lambda.result_ttl_in_seconds) == a.lambda.result_ttl_in_seconds && (a.lambda.result_ttl_in_seconds == 0 || length(a.lambda.identity_sources) > 0)
      )
    ])
    error_message = "Invalid lambda.result_ttl_in_seconds: ${join(", ", [for key, a in var.authorizers : "${key} (${a.lambda.result_ttl_in_seconds}, ${length(a.lambda.identity_sources)} identity sources)" if a.lambda == null ? false : (a.lambda.result_ttl_in_seconds == null ? false : !(a.lambda.result_ttl_in_seconds >= 0 && a.lambda.result_ttl_in_seconds <= 3600 && floor(a.lambda.result_ttl_in_seconds) == a.lambda.result_ttl_in_seconds && (a.lambda.result_ttl_in_seconds == 0 || length(a.lambda.identity_sources) > 0)))])}. Allowed: whole seconds 0 to 3600; a value above 0 (caching) needs at least one identity source."
  }

  validation {
    condition     = alltrue([for a in values(var.authorizers) : a.lambda == null ? true : (a.lambda.credentials_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", a.lambda.credentials_arn)))])
    error_message = "Invalid lambda.credentials_arn: ${join(", ", [for key, a in var.authorizers : "${key} (${a.lambda.credentials_arn})" if a.lambda == null ? false : (a.lambda.credentials_arn == null ? false : !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", a.lambda.credentials_arn)))])}. Allowed: null or an IAM role ARN arn:<partition>:iam::<account>:role/<name>."
  }
}

variable "integrations" {
  description = "Integrations keyed by a stable key. Each entry sets exactly one target object: lambda = { invoke_arn } (a Lambda invoke ARN), http = { url } (an https:// URL), load_balancer = { listener_arn } (an ELB listener), cloud_map = { service_arn } (a Cloud Map service) or aws_service = { subtype, credentials_arn } (HTTP only). The module decides the integration kind from which object is set, never from the ARN or URL value, so values that are unknown at plan (a function created in the same apply) work. load_balancer and cloud_map need vpc_link (a vpc_links key) and tls_server_name unless plaintext_private_ok = true. websocket holds the WEBSOCKET-only fields; a WEBSOCKET integration with no target object is a MOCK."
  type = map(object({
    lambda = optional(object({
      invoke_arn = string
    }), null)
    http = optional(object({
      url = string
    }), null)
    load_balancer = optional(object({
      listener_arn = string
    }), null)
    cloud_map = optional(object({
      service_arn = string
    }), null)
    aws_service = optional(object({
      subtype         = string
      credentials_arn = string
    }), null)
    method                 = optional(string, null)
    payload_format_version = optional(string, null)
    timeout_milliseconds   = optional(number, null)
    vpc_link               = optional(string, null)
    tls_server_name        = optional(string, null)
    plaintext_private_ok   = optional(bool, false)
    description            = optional(string, null)
    request_parameters     = optional(map(string), {})
    response_parameters    = optional(map(map(string)), {})
    websocket = optional(object({
      type                          = optional(string, null)
      content_handling_strategy     = optional(string, null)
      passthrough_behavior          = optional(string, null)
      request_templates             = optional(map(string), {})
      template_selection_expression = optional(string, null)
      credentials_arn               = optional(string, null)
      responses = optional(map(object({
        integration_response_key      = string
        content_handling_strategy     = optional(string, null)
        response_templates            = optional(map(string), {})
        template_selection_expression = optional(string, null)
      })), {})
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.integrations) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))])
    error_message = "integrations keys ${jsonencode([for key in keys(var.integrations) : key if !can(regex("^[a-z][a-z0-9_]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,31}$."
  }

  validation {
    condition     = var.api.protocol_type != "HTTP" || length(var.integrations) <= 300
    error_message = "integrations has ${length(var.integrations)} entries. Allowed: at most 300 per HTTP API (AWS quota, not adjustable)."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : length([for target in [i.lambda, i.http, i.load_balancer, i.cloud_map, i.aws_service] : target if target != null]) == 1 || (
        length([for target in [i.lambda, i.http, i.load_balancer, i.cloud_map, i.aws_service] : target if target != null]) == 0 && var.api.protocol_type == "WEBSOCKET" && try(i.websocket.type, null) == "MOCK"
      )
    ])
    error_message = "Integrations without exactly one target object: ${join(", ", [
      for key, i in var.integrations : "${key} (${jsonencode([for name, target in { lambda = i.lambda, http = i.http, load_balancer = i.load_balancer, cloud_map = i.cloud_map, aws_service = i.aws_service } : name if target != null])})" if !(length([for target in [i.lambda, i.http, i.load_balancer, i.cloud_map, i.aws_service] : target if target != null]) == 1 || (
        length([for target in [i.lambda, i.http, i.load_balancer, i.cloud_map, i.aws_service] : target if target != null]) == 0 && var.api.protocol_type == "WEBSOCKET" && try(i.websocket.type, null) == "MOCK"
      ))
    ])}. Allowed: exactly one of lambda, http, load_balancer, cloud_map or aws_service; none only for a WEBSOCKET integration with websocket.type = MOCK."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : (
        (i.lambda == null ? true : can(regex("^arn:aws[a-z-]*:apigateway:[a-z0-9-]+:lambda:path/2015-03-31/functions/arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+/invocations$", i.lambda.invoke_arn)))
        && (i.http == null ? true : can(regex("^https://\\S+$", i.http.url)))
        && (i.load_balancer == null ? true : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:listener/.+$", i.load_balancer.listener_arn)))
        && (i.cloud_map == null ? true : can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:service/.+$", i.cloud_map.service_arn)))
      )
    ])
    error_message = "Invalid integration targets: ${join(", ", [
      for key, i in var.integrations : "${key} (${jsonencode({ for name, value in { "lambda.invoke_arn" = try(i.lambda.invoke_arn, null), "http.url" = try(i.http.url, null), "load_balancer.listener_arn" = try(i.load_balancer.listener_arn, null), "cloud_map.service_arn" = try(i.cloud_map.service_arn, null) } : name => value if value != null })})" if !(
        (i.lambda == null ? true : can(regex("^arn:aws[a-z-]*:apigateway:[a-z0-9-]+:lambda:path/2015-03-31/functions/arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:.+/invocations$", i.lambda.invoke_arn)))
        && (i.http == null ? true : can(regex("^https://\\S+$", i.http.url)))
        && (i.load_balancer == null ? true : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:listener/.+$", i.load_balancer.listener_arn)))
        && (i.cloud_map == null ? true : can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:service/.+$", i.cloud_map.service_arn)))
      )
    ])}. Allowed: lambda.invoke_arn a Lambda invoke ARN (...:apigateway:<region>:lambda:path/2015-03-31/functions/<function ARN>/invocations), http.url an https:// URL (plaintext http:// is not allowed), load_balancer.listener_arn an ELB listener ARN (...:elasticloadbalancing:...:listener/...), cloud_map.service_arn a Cloud Map service ARN (...:servicediscovery:...:service/...)."
  }

  validation {
    condition = var.api.protocol_type != "WEBSOCKET" || alltrue([
      for i in values(var.integrations) : i.payload_format_version == null && length(i.response_parameters) == 0 && i.tls_server_name == null && i.vpc_link == null && i.aws_service == null && i.load_balancer == null && i.cloud_map == null
    ])
    error_message = "HTTP-only integration settings on a WEBSOCKET API: ${join(", ", [for key, i in var.integrations : key if !(i.payload_format_version == null && length(i.response_parameters) == 0 && i.tls_server_name == null && i.vpc_link == null && i.aws_service == null && i.load_balancer == null && i.cloud_map == null)])}. Allowed on WEBSOCKET: no payload_format_version, response_parameters, tls_server_name, vpc_link, aws_service, load_balancer or cloud_map."
  }

  validation {
    condition     = var.api.protocol_type != "HTTP" || alltrue([for i in values(var.integrations) : i.websocket == null])
    error_message = "integrations ${jsonencode([for key, i in var.integrations : key if i.websocket != null])} set websocket on an HTTP API. Allowed: websocket (including the AWS, HTTP and MOCK integration types) only with protocol_type WEBSOCKET."
  }

  validation {
    condition     = alltrue([for i in values(var.integrations) : (i.load_balancer != null || i.cloud_map != null) == (i.vpc_link != null)])
    error_message = "Wrong vpc_link use: ${join(", ", [for key, i in var.integrations : "${key} (${i.load_balancer != null || i.cloud_map != null ? "private target" : "non-private target"}, vpc_link ${coalesce(i.vpc_link, "not set")})" if(i.load_balancer != null || i.cloud_map != null) != (i.vpc_link != null)])}. Allowed: vpc_link is required for load_balancer and cloud_map targets and not allowed for any other target."
  }

  validation {
    condition     = alltrue([for i in values(var.integrations) : i.vpc_link == null ? true : contains(keys(var.vpc_links), i.vpc_link)])
    error_message = "integrations name unknown vpc_links keys: ${join(", ", [for key, i in var.integrations : "${key} (${i.vpc_link})" if i.vpc_link == null ? false : !contains(keys(var.vpc_links), i.vpc_link)])}. Allowed: keys of vpc_links: ${jsonencode(keys(var.vpc_links))}."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : (i.load_balancer != null || i.cloud_map != null)
      ? (i.tls_server_name != null || i.plaintext_private_ok)
      : (i.tls_server_name == null && !i.plaintext_private_ok)
    ])
    error_message = "Wrong TLS settings: ${join(", ", [for key, i in var.integrations : "${key} (tls_server_name ${coalesce(i.tls_server_name, "not set")}, plaintext_private_ok = ${i.plaintext_private_ok})" if !((i.load_balancer != null || i.cloud_map != null) ? (i.tls_server_name != null || i.plaintext_private_ok) : (i.tls_server_name == null && !i.plaintext_private_ok))])}. Allowed: a private (load_balancer or cloud_map) target needs tls_server_name, or plaintext_private_ok = true as an explicit opt-in to plaintext; other targets set neither."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : i.timeout_milliseconds == null ? true : (
        i.timeout_milliseconds >= 50 && i.timeout_milliseconds <= (var.api.protocol_type == "WEBSOCKET" ? 29000 : 30000) && floor(i.timeout_milliseconds) == i.timeout_milliseconds
      )
    ])
    error_message = "Invalid timeout_milliseconds: ${join(", ", [for key, i in var.integrations : "${key} (${i.timeout_milliseconds})" if i.timeout_milliseconds == null ? false : !(i.timeout_milliseconds >= 50 && i.timeout_milliseconds <= (var.api.protocol_type == "WEBSOCKET" ? 29000 : 30000) && floor(i.timeout_milliseconds) == i.timeout_milliseconds)])}. Allowed: whole milliseconds from 50 to ${var.api.protocol_type == "WEBSOCKET" ? 29000 : 30000} for protocol_type ${var.api.protocol_type}."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : i.aws_service == null ? true : (
        contains([
          "EventBridge-PutEvents", "SQS-SendMessage", "SQS-ReceiveMessage", "SQS-DeleteMessage", "SQS-PurgeQueue",
          "AppConfig-GetConfiguration", "Kinesis-PutRecord", "StepFunctions-StartExecution", "StepFunctions-StartSyncExecution", "StepFunctions-StopExecution",
        ], i.aws_service.subtype)
        && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", i.aws_service.credentials_arn))
        && length(i.request_parameters) > 0
      )
    ])
    error_message = "Invalid aws_service integrations: ${join(", ", [
      for key, i in var.integrations : "${key} (subtype = ${i.aws_service.subtype}, credentials_arn = ${i.aws_service.credentials_arn}, ${length(i.request_parameters)} request_parameters)" if i.aws_service == null ? false : !(
        contains([
          "EventBridge-PutEvents", "SQS-SendMessage", "SQS-ReceiveMessage", "SQS-DeleteMessage", "SQS-PurgeQueue",
          "AppConfig-GetConfiguration", "Kinesis-PutRecord", "StepFunctions-StartExecution", "StepFunctions-StartSyncExecution", "StepFunctions-StopExecution",
        ], i.aws_service.subtype)
        && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", i.aws_service.credentials_arn))
        && length(i.request_parameters) > 0
      )
    ])}. Allowed: subtype EventBridge-PutEvents, SQS-SendMessage, SQS-ReceiveMessage, SQS-DeleteMessage, SQS-PurgeQueue, AppConfig-GetConfiguration, Kinesis-PutRecord, StepFunctions-StartExecution, StepFunctions-StartSyncExecution or StepFunctions-StopExecution; credentials_arn an IAM role ARN; request_parameters with the subtype's parameters."
  }

  # AWS accepts payload format 2.0 only for Lambda proxy integrations; every other integration takes 1.0.
  validation {
    condition     = alltrue([for i in values(var.integrations) : i.payload_format_version == null ? true : (i.payload_format_version == "1.0" || (i.payload_format_version == "2.0" && i.lambda != null))])
    error_message = "Invalid payload_format_version: ${join(", ", [for key, i in var.integrations : "${key} (${i.payload_format_version}, ${i.lambda != null ? "lambda" : "not a lambda"} integration)" if i.payload_format_version == null ? false : !(i.payload_format_version == "1.0" || (i.payload_format_version == "2.0" && i.lambda != null))])}. Allowed: 1.0 or 2.0 for lambda integrations (default 2.0); only 1.0 for http, load_balancer, cloud_map and aws_service integrations (default 1.0). HTTP only."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : i.method == null ? true : (
        contains(["ANY", "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"], i.method)
        && (i.lambda != null ? i.method == "POST" : true)
      )
    ])
    error_message = "Invalid method: ${join(", ", [for key, i in var.integrations : "${key} (${i.method})" if i.method == null ? false : !(contains(["ANY", "GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS"], i.method) && (i.lambda != null ? i.method == "POST" : true))])}. Allowed: ANY, GET, POST, PUT, PATCH, DELETE, HEAD or OPTIONS; lambda integrations only POST."
  }

  validation {
    condition = alltrue([
      for i in values(var.integrations) : i.websocket == null ? true : (
        (i.websocket.type == null ? true : (
          i.lambda != null ? contains(["AWS", "AWS_PROXY"], i.websocket.type) : (
            i.http != null ? contains(["HTTP", "HTTP_PROXY"], i.websocket.type) : i.websocket.type == "MOCK"
          )
        ))
        && (i.websocket.content_handling_strategy == null ? true : contains(["CONVERT_TO_BINARY", "CONVERT_TO_TEXT"], i.websocket.content_handling_strategy))
        && (i.websocket.passthrough_behavior == null ? true : contains(["WHEN_NO_MATCH", "NEVER", "WHEN_NO_TEMPLATES"], i.websocket.passthrough_behavior))
        && (i.websocket.credentials_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", i.websocket.credentials_arn)))
        && alltrue([for r in values(i.websocket.responses) : length(r.integration_response_key) > 0 && (r.content_handling_strategy == null ? true : contains(["CONVERT_TO_BINARY", "CONVERT_TO_TEXT"], r.content_handling_strategy))])
      )
    ])
    error_message = "Invalid websocket integration settings: ${join(", ", [
      for key, i in var.integrations : "${key} (type = ${jsonencode(try(i.websocket.type, null))}, target ${i.lambda != null ? "lambda" : (i.http != null ? "http" : "none")})" if i.websocket == null ? false : !(
        (i.websocket.type == null ? true : (
          i.lambda != null ? contains(["AWS", "AWS_PROXY"], i.websocket.type) : (
            i.http != null ? contains(["HTTP", "HTTP_PROXY"], i.websocket.type) : i.websocket.type == "MOCK"
          )
        ))
        && (i.websocket.content_handling_strategy == null ? true : contains(["CONVERT_TO_BINARY", "CONVERT_TO_TEXT"], i.websocket.content_handling_strategy))
        && (i.websocket.passthrough_behavior == null ? true : contains(["WHEN_NO_MATCH", "NEVER", "WHEN_NO_TEMPLATES"], i.websocket.passthrough_behavior))
        && (i.websocket.credentials_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", i.websocket.credentials_arn)))
        && alltrue([for r in values(i.websocket.responses) : length(r.integration_response_key) > 0 && (r.content_handling_strategy == null ? true : contains(["CONVERT_TO_BINARY", "CONVERT_TO_TEXT"], r.content_handling_strategy))])
      )
    ])}. Allowed: type AWS or AWS_PROXY for lambda targets, HTTP or HTTP_PROXY for http targets, MOCK without a target; content_handling_strategy CONVERT_TO_BINARY or CONVERT_TO_TEXT; passthrough_behavior WHEN_NO_MATCH, NEVER or WHEN_NO_TEMPLATES; credentials_arn an IAM role ARN; each response with a non-empty integration_response_key."
  }

  validation {
    condition     = alltrue(flatten([for i in values(var.integrations) : [for code, mappings in i.response_parameters : can(regex("^[2-5][0-9]{2}$", code)) && length(mappings) > 0]]))
    error_message = "Invalid response_parameters: ${join(", ", flatten([for key, i in var.integrations : [for code, mappings in i.response_parameters : "${key}.${code}" if !(can(regex("^[2-5][0-9]{2}$", code)) && length(mappings) > 0)]]))}. Allowed: keys are HTTP status codes 200 to 599, each with at least one mapping."
  }
}

variable "routes" {
  description = "Routes keyed by a stable key. route_key is \"<METHOD> /<path>\" or $default on HTTP, and $connect, $disconnect, $default or a custom key on WEBSOCKET. integration is an integrations key. authorization is required with no default: type NONE is the explicit opt-in to unauthenticated access; JWT and CUSTOM name an authorizers key. websocket holds the WEBSOCKET-only fields; request_models and response_models values are websocket_models keys."
  type = map(object({
    route_key   = string
    integration = string
    authorization = optional(object({
      type       = optional(string)
      authorizer = optional(string)
      scopes     = optional(list(string), [])
    }))
    operation_name = optional(string, null)
    websocket = optional(object({
      model_selection_expression          = optional(string, null)
      request_models                      = optional(map(string), {})
      request_parameters                  = optional(map(bool), {})
      route_response_selection_expression = optional(string, null)
      responses = optional(map(object({
        route_response_key         = string
        model_selection_expression = optional(string, null)
        response_models            = optional(map(string), {})
      })), {})
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.routes) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))])
    error_message = "routes keys ${jsonencode([for key in keys(var.routes) : key if !can(regex("^[a-z][a-z0-9_]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,31}$."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : contains(keys(var.integrations), r.integration)])
    error_message = "routes name unknown integrations keys: ${join(", ", [for key, r in var.routes : "${key} (${r.integration})" if !contains(keys(var.integrations), r.integration)])}. Allowed: keys of integrations: ${jsonencode(keys(var.integrations))}."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : try(r.authorization.type, null) != null])
    error_message = "routes without authorization.type: ${join(", ", [for key, r in var.routes : key if try(r.authorization.type, null) == null])}. authorization has no default. Set type = \"NONE\" to opt into unauthenticated access, or AWS_IAM, JWT (HTTP) or CUSTOM."
  }

  validation {
    condition = alltrue([
      for r in values(var.routes) : try(r.authorization.type, null) == null ? true : contains(var.api.protocol_type == "WEBSOCKET" ? ["NONE", "AWS_IAM", "CUSTOM"] : ["NONE", "AWS_IAM", "JWT", "CUSTOM"], r.authorization.type)
    ])
    error_message = "Invalid authorization.type: ${join(", ", [for key, r in var.routes : "${key} (${r.authorization.type})" if try(r.authorization.type, null) == null ? false : !contains(var.api.protocol_type == "WEBSOCKET" ? ["NONE", "AWS_IAM", "CUSTOM"] : ["NONE", "AWS_IAM", "JWT", "CUSTOM"], r.authorization.type)])}. Allowed for ${var.api.protocol_type}: ${var.api.protocol_type == "WEBSOCKET" ? "NONE, AWS_IAM, CUSTOM" : "NONE, AWS_IAM, JWT, CUSTOM"}."
  }

  # Checks only routes whose authorization.type is valid for the protocol. The two rules above report a
  # missing or invalid type, so a bad type (JWT on WEBSOCKET) raises one error, not two.
  validation {
    condition = alltrue([
      for r in values(var.routes) : !contains(var.api.protocol_type == "WEBSOCKET" ? ["NONE", "AWS_IAM", "CUSTOM"] : ["NONE", "AWS_IAM", "JWT", "CUSTOM"], coalesce(try(r.authorization.type, null), "unset")) ? true : (
        contains(["JWT", "CUSTOM"], r.authorization.type)
        ? (r.authorization.authorizer != null && try(var.authorizers[r.authorization.authorizer][r.authorization.type == "JWT" ? "jwt" : "lambda"], null) != null)
        : r.authorization.authorizer == null
      )
    ])
    error_message = "Wrong authorizer references: ${join(", ", [
      for key, r in var.routes : "${key} (type ${r.authorization.type}, authorizer ${coalesce(r.authorization.authorizer, "not set")})" if !contains(var.api.protocol_type == "WEBSOCKET" ? ["NONE", "AWS_IAM", "CUSTOM"] : ["NONE", "AWS_IAM", "JWT", "CUSTOM"], coalesce(try(r.authorization.type, null), "unset")) ? false : !(
        contains(["JWT", "CUSTOM"], r.authorization.type)
        ? (r.authorization.authorizer != null && try(var.authorizers[r.authorization.authorizer][r.authorization.type == "JWT" ? "jwt" : "lambda"], null) != null)
        : r.authorization.authorizer == null
      )
    ])}. Allowed: JWT names a jwt authorizer and CUSTOM a lambda authorizer from authorizers (${jsonencode(keys(var.authorizers))}); NONE and AWS_IAM name none."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : try(r.authorization.type, null) == "JWT" ? length(r.authorization.scopes) <= 10 : length(try(r.authorization.scopes, [])) == 0])
    error_message = "Invalid authorization.scopes: ${join(", ", [for key, r in var.routes : "${key} (type ${try(r.authorization.type, "null")}, ${length(try(r.authorization.scopes, []))} scopes)" if !(try(r.authorization.type, null) == "JWT" ? length(r.authorization.scopes) <= 10 : length(try(r.authorization.scopes, [])) == 0)])}. Allowed: up to 10 scopes, only with type JWT."
  }

  validation {
    condition     = var.api.protocol_type != "WEBSOCKET" || alltrue([for r in values(var.routes) : try(r.authorization.type, null) == "CUSTOM" ? r.route_key == "$connect" : true])
    error_message = "Lambda authorizers (type CUSTOM) on WEBSOCKET routes other than $connect: ${join(", ", [for key, r in var.routes : "${key} (${r.route_key})" if try(r.authorization.type, null) == "CUSTOM" && r.route_key != "$connect"])}. Allowed: CUSTOM only on the $connect route of a WEBSOCKET API."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : var.api.protocol_type == "WEBSOCKET" ? length(r.route_key) > 0 : can(regex("^(\\$default|[A-Z]+ /.*)$", r.route_key))])
    error_message = "Invalid route_key: ${join(", ", [for key, r in var.routes : "${key} (${jsonencode(r.route_key)})" if !(var.api.protocol_type == "WEBSOCKET" ? length(r.route_key) > 0 : can(regex("^(\\$default|[A-Z]+ /.*)$", r.route_key)))])}. Allowed on ${var.api.protocol_type}: ${var.api.protocol_type == "WEBSOCKET" ? "$connect, $disconnect, $default or a non-empty custom key" : "$default or \"<METHOD> /<path>\" (for example \"GET /items/{id}\", \"ANY /{proxy+}\")"}."
  }

  validation {
    condition     = length(distinct([for r in values(var.routes) : r.route_key])) == length(var.routes)
    error_message = "Duplicate route_key values: ${jsonencode(distinct([for r in values(var.routes) : r.route_key if length([for o in values(var.routes) : o if o.route_key == r.route_key]) > 1]))}. Allowed: each route_key once per API."
  }

  validation {
    condition     = var.api.protocol_type != "HTTP" || alltrue([for r in values(var.routes) : r.websocket == null])
    error_message = "routes ${jsonencode([for key, r in var.routes : key if r.websocket != null])} set websocket on an HTTP API. Allowed: websocket (models, request parameters, route responses) only with protocol_type WEBSOCKET."
  }

  validation {
    condition = alltrue([
      for r in values(var.routes) : r.websocket == null ? true : alltrue([
        for model in concat(values(r.websocket.request_models), flatten([for resp in values(r.websocket.responses) : values(resp.response_models)])) : contains(keys(var.websocket_models), model)
      ])
    ])
    error_message = "routes name unknown websocket_models keys: ${join(", ", flatten([for key, r in var.routes : r.websocket == null ? [] : [for model in concat(values(r.websocket.request_models), flatten([for resp in values(r.websocket.responses) : values(resp.response_models)])) : "${key} (${model})" if !contains(keys(var.websocket_models), model)]]))}. Allowed: keys of websocket_models: ${jsonencode(keys(var.websocket_models))}."
  }

  validation {
    condition     = alltrue([for r in values(var.routes) : r.operation_name == null ? true : length(r.operation_name) >= 1 && length(r.operation_name) <= 64])
    error_message = "Invalid operation_name: ${join(", ", [for key, r in var.routes : key if r.operation_name == null ? false : !(length(r.operation_name) >= 1 && length(r.operation_name) <= 64)])}. Allowed: 1 to 64 characters."
  }
}

variable "stages" {
  description = "Stages keyed by a stable key. Empty (the default) on HTTP gives one stage named $default (key default); WEBSOCKET needs at least one explicit stage. name defaults to the key and may contain only letters, digits, - and _, or be $default. auto_deploy defaults to true on HTTP and false on WEBSOCKET (WEBSOCKET rejects true); a stage with auto_deploy = false uses the module's one manual deployment. throttling defaults to rate 100 and burst 200 and detailed_metrics_enabled to false (module defaults, applied to every stage including the implicit $default). websocket holds WEBSOCKET-only execution logging and client certificate settings."
  type = map(object({
    name        = optional(string, null)
    description = optional(string, null)
    auto_deploy = optional(bool, null)
    variables   = optional(map(string), {})
    # null means the module default in local.stage_defaults, shared with the implicit $default stage.
    throttling = optional(object({
      rate_limit  = optional(number, null)
      burst_limit = optional(number, null)
    }), {})
    detailed_metrics_enabled = optional(bool, null)
    route_settings = optional(map(object({
      route_key                = string
      detailed_metrics_enabled = optional(bool, null)
      throttling_rate_limit    = optional(number, null)
      throttling_burst_limit   = optional(number, null)
      logging_level            = optional(string, null)
      data_trace_enabled       = optional(bool, null)
    })), {})
    websocket = optional(object({
      logging_level         = optional(string, null)
      data_trace_enabled    = optional(bool, null)
      client_certificate_id = optional(string, null)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.stages) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))])
    error_message = "stages keys ${jsonencode([for key in keys(var.stages) : key if !can(regex("^[a-z][a-z0-9_]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_]{0,31}$."
  }

  # The implicit $default stage is an HTTP API convention; a WEBSOCKET API names its stages explicitly.
  validation {
    condition     = var.api.protocol_type == "HTTP" || length(var.stages) >= 1
    error_message = "stages is empty on a WEBSOCKET API. Allowed: at least one explicit stage on WEBSOCKET, for example { live = {} }. Only HTTP APIs get the implicit $default stage."
  }

  validation {
    condition = alltrue([
      for key, s in var.stages : length(coalesce(s.name, key)) <= 128 && (coalesce(s.name, key) == "$default" || can(regex("^[A-Za-z0-9_-]+$", coalesce(s.name, key))))
    ]) && length(distinct([for key, s in var.stages : coalesce(s.name, key)])) == length(var.stages)
    error_message = "Invalid or duplicate stage names: ${jsonencode({ for key, s in var.stages : key => coalesce(s.name, key) })}. Allowed: $default, or 1 to 128 letters, digits, - and _; each name once per API."
  }

  validation {
    condition     = alltrue([for s in values(var.stages) : s.description == null ? true : length(s.description) <= 1024])
    error_message = "Stage descriptions too long: ${join(", ", [for key, s in var.stages : "${key} (${length(s.description)})" if s.description == null ? false : length(s.description) > 1024])}. Allowed: at most 1024 characters."
  }

  validation {
    condition = alltrue([
      for s in values(var.stages) : length(s.variables) <= 100 && alltrue([
        for k, v in s.variables : length(k) <= 64 && can(regex("^[A-Za-z0-9_]+$", k)) && length(v) <= 512 && can(regex("^[A-Za-z0-9._~:/?#&=,-]+$", v))
      ])
    ])
    error_message = "Invalid stage variables: ${join(", ", [
      for key, s in var.stages : "${key} (${length(s.variables)} variables; invalid ${jsonencode([for k, v in s.variables : k if !(length(k) <= 64 && can(regex("^[A-Za-z0-9_]+$", k)) && length(v) <= 512 && can(regex("^[A-Za-z0-9._~:/?#&=,-]+$", v)))])})" if !(length(s.variables) <= 100 && alltrue([
        for k, v in s.variables : length(k) <= 64 && can(regex("^[A-Za-z0-9_]+$", k)) && length(v) <= 512 && can(regex("^[A-Za-z0-9._~:/?#&=,-]+$", v))
      ]))
    ])}. Allowed: at most 100 variables per stage; names 1 to 64 letters, digits and _; values 1 to 512 characters of letters, digits and - . _ ~ : / ? # & = , (AWS limits)."
  }

  validation {
    condition     = var.api.protocol_type != "WEBSOCKET" || alltrue([for s in values(var.stages) : s.auto_deploy != true])
    error_message = "auto_deploy = true on WEBSOCKET stages: ${jsonencode([for key, s in var.stages : key if s.auto_deploy == true])}. Allowed: auto_deploy null or false on WEBSOCKET (the module deploys with a manual deployment)."
  }

  validation {
    condition = alltrue([
      for s in values(var.stages) : alltrue([
        for value in concat([s.throttling.rate_limit, s.throttling.burst_limit], flatten([for rs in values(s.route_settings) : [rs.throttling_rate_limit, rs.throttling_burst_limit]])) : value == null ? true : value >= 0
      ])
    ])
    error_message = "Negative throttling limits on stages: ${jsonencode([for key, s in var.stages : key if !alltrue([for value in concat([s.throttling.rate_limit, s.throttling.burst_limit], flatten([for rs in values(s.route_settings) : [rs.throttling_rate_limit, rs.throttling_burst_limit]])) : value == null ? true : value >= 0])])}. Allowed: rate and burst limits >= 0."
  }

  validation {
    condition = var.api.protocol_type != "HTTP" || alltrue([
      for s in values(var.stages) : s.websocket == null && alltrue([for rs in values(s.route_settings) : rs.logging_level == null && rs.data_trace_enabled == null])
    ])
    error_message = "WEBSOCKET-only stage settings on an HTTP API: ${jsonencode([for key, s in var.stages : key if !(s.websocket == null && alltrue([for rs in values(s.route_settings) : rs.logging_level == null && rs.data_trace_enabled == null]))])}. Allowed on HTTP: no websocket object and no route_settings logging_level or data_trace_enabled."
  }

  validation {
    condition = alltrue([
      for s in values(var.stages) : alltrue([
        for level in concat([try(s.websocket.logging_level, null)], [for rs in values(s.route_settings) : rs.logging_level]) : level == null ? true : contains(["ERROR", "INFO", "OFF"], level)
      ])
    ])
    error_message = "Invalid logging_level on stages: ${jsonencode([for key, s in var.stages : key if !alltrue([for level in concat([try(s.websocket.logging_level, null)], [for rs in values(s.route_settings) : rs.logging_level]) : level == null ? true : contains(["ERROR", "INFO", "OFF"], level)])])}. Allowed: ERROR, INFO or OFF."
  }

  validation {
    condition     = alltrue(flatten([for s in values(var.stages) : [for rs in values(s.route_settings) : contains([for r in values(var.routes) : r.route_key], rs.route_key)]]))
    error_message = "route_settings name unknown route keys: ${join(", ", flatten([for key, s in var.stages : [for rk, rs in s.route_settings : "${key}.${rk} (${rs.route_key})" if !contains([for r in values(var.routes) : r.route_key], rs.route_key)]]))}. Allowed: route_key values of routes: ${jsonencode([for r in values(var.routes) : r.route_key])}."
  }

  validation {
    condition     = alltrue([for s in values(var.stages) : coalesce(s.auto_deploy, var.api.protocol_type == "HTTP")]) || length(var.routes) > 0
    error_message = "A stage with a manual deployment (auto_deploy false, or any WEBSOCKET stage) needs at least one route; CreateDeployment fails on an API without routes. Got ${length(var.routes)} routes."
  }
}

variable "logging" {
  description = "Access logging. enabled (default true) creates one log group /aws/apigateway/<application>-<environment>-<name> through the log-group child, encrypted with kms_key_arn, shared by every stage. format null uses the module's default JSON format for the protocol; a custom format is a single line of at most 3 KB. retention_in_days defaults to 90 (module default)."
  type = object({
    enabled           = optional(bool, true)
    retention_in_days = optional(number, 90)
    format            = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }

  validation {
    condition     = var.logging.format == null ? true : length(trimspace(var.logging.format)) > 0 && !can(regex("[\\r\\n]", var.logging.format)) && length(var.logging.format) <= 3072
    error_message = "logging.format must be a non-empty single line (no newline) of at most 3072 characters (3 KB access log template quota). Got ${var.logging.format == null ? 0 : length(var.logging.format)} characters${var.logging.format == null ? "" : (can(regex("[\\r\\n]", var.logging.format)) ? " with a newline" : "")}."
  }

  validation {
    condition     = !var.logging.enabled || can(regex("^[A-Za-z0-9._/-]+$", "${var.application}-${var.environment}-${var.name}"))
    error_message = "With logging.enabled the log group is /aws/apigateway/${var.application}-${var.environment}-${var.name}, which may contain only A-Z a-z 0-9 . _ / -. Change application or name, or set logging.enabled = false."
  }
}

variable "custom_domains" {
  description = "Regional custom domain names keyed by a stable key. create = true (default) creates the domain with certificate_arn (an ACM certificate in this Region; TLS 1.2 policy fixed). create = false maps an existing domain and forbids certificate_arn, ownership_verification_certificate_arn and mutual_tls. mutual_tls needs api.disable_execute_api_endpoint = true. mappings map a stages key to an optional base_path."
  type = map(object({
    domain_name                            = string
    create                                 = optional(bool, true)
    certificate_arn                        = optional(string, null)
    ownership_verification_certificate_arn = optional(string, null)
    ip_address_type                        = optional(string, "ipv4")
    mutual_tls = optional(object({
      truststore_uri     = string
      truststore_version = optional(string, null)
    }), null)
    mappings = optional(map(object({
      stage     = string
      base_path = optional(string, null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.custom_domains) : can(regex("^[a-z][a-z0-9_]{0,31}$", key))]) && length(distinct([for d in values(var.custom_domains) : lower(d.domain_name)])) == length(var.custom_domains)
    error_message = "custom_domains keys must match ^[a-z][a-z0-9_]{0,31}$ and each domain_name may appear once. Got keys ${jsonencode(keys(var.custom_domains))} and domain names ${jsonencode([for d in values(var.custom_domains) : d.domain_name])}."
  }

  validation {
    condition = alltrue([
      for d in values(var.custom_domains) : length(d.domain_name) <= 255 && can(regex("^(\\*\\.)?([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\\.)+[A-Za-z]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$", d.domain_name))
    ])
    error_message = "Invalid domain_name: ${join(", ", [for key, d in var.custom_domains : "${key} (${d.domain_name})" if !(length(d.domain_name) <= 255 && can(regex("^(\\*\\.)?([A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?\\.)+[A-Za-z]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$", d.domain_name)))])}. Allowed: an RFC 1035 name of at most 255 characters with labels of at most 63 characters; a wildcard (*.) only as the first label."
  }

  validation {
    condition = alltrue([
      for d in values(var.custom_domains) : d.create
      ? (d.certificate_arn != null && can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", coalesce(d.certificate_arn, "-"))) && (d.ownership_verification_certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", d.ownership_verification_certificate_arn))))
      : (d.certificate_arn == null && d.ownership_verification_certificate_arn == null && d.mutual_tls == null)
    ])
    error_message = "Wrong certificate settings: ${join(", ", [
      for key, d in var.custom_domains : "${key} (create = ${d.create}, certificate_arn = ${coalesce(d.certificate_arn, "null")}, mutual_tls ${d.mutual_tls == null ? "not set" : "set"})" if !(d.create
        ? (d.certificate_arn != null && can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", coalesce(d.certificate_arn, "-"))) && (d.ownership_verification_certificate_arn == null ? true : can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/[0-9a-f-]+$", d.ownership_verification_certificate_arn))))
      : (d.certificate_arn == null && d.ownership_verification_certificate_arn == null && d.mutual_tls == null))
    ])}. Allowed: create = true needs certificate_arn (and an optional ownership_verification_certificate_arn) as ACM certificate ARNs arn:<partition>:acm:<region>:<account>:certificate/<id>; create = false sets none of certificate_arn, ownership_verification_certificate_arn or mutual_tls."
  }

  validation {
    condition     = alltrue([for d in values(var.custom_domains) : contains(["ipv4", "dualstack"], d.ip_address_type)])
    error_message = "Invalid ip_address_type: ${join(", ", [for key, d in var.custom_domains : "${key} (${d.ip_address_type})" if !contains(["ipv4", "dualstack"], d.ip_address_type)])}. Allowed: ipv4 or dualstack."
  }

  validation {
    condition = alltrue([
      for d in values(var.custom_domains) : d.mutual_tls == null ? true : can(regex("^s3://[^/]+/.+", d.mutual_tls.truststore_uri)) && var.api.disable_execute_api_endpoint
    ])
    error_message = "Invalid mutual_tls: ${join(", ", [for key, d in var.custom_domains : "${key} (truststore_uri = ${d.mutual_tls.truststore_uri})" if d.mutual_tls == null ? false : !(can(regex("^s3://[^/]+/.+", d.mutual_tls.truststore_uri)) && var.api.disable_execute_api_endpoint)])} with api.disable_execute_api_endpoint = ${var.api.disable_execute_api_endpoint}. Allowed: truststore_uri s3://<bucket>/<key>, and api.disable_execute_api_endpoint = true so clients cannot bypass mutual TLS through the default endpoint."
  }

  validation {
    condition = alltrue(flatten([
      for d in values(var.custom_domains) : [
        for m in values(d.mappings) : contains(keys(local.stages), m.stage) && (m.base_path == null ? true : length(m.base_path) >= 1 && length(m.base_path) <= 300 && can(regex("^[A-Za-z0-9$\\-_.+!*'()/]+$", m.base_path)))
      ]
    ]))
    error_message = "Invalid mappings: ${join(", ", flatten([for key, d in var.custom_domains : [for mk, m in d.mappings : "${key}.${mk} (stage = ${m.stage}, base_path = ${jsonencode(m.base_path)})" if !(contains(keys(local.stages), m.stage) && (m.base_path == null ? true : length(m.base_path) >= 1 && length(m.base_path) <= 300 && can(regex("^[A-Za-z0-9$\\-_.+!*'()/]+$", m.base_path))))]]))}. Allowed: stage is a stage key (${jsonencode(keys(local.stages))}; default when stages is empty on HTTP); base_path is null or 1 to 300 characters of letters, digits and $ - _ . + ! * ' ( ) /."
  }

  validation {
    condition = alltrue([
      for d in values(var.custom_domains) : alltrue([for mk in keys(d.mappings) : can(regex("^[a-z][a-z0-9_]{0,31}$", mk))]) && length(distinct([for m in values(d.mappings) : coalesce(m.base_path, "(root)")])) == length(d.mappings)
    ])
    error_message = "Invalid mapping keys or duplicate base paths on domains: ${jsonencode([for key, d in var.custom_domains : key if !(alltrue([for mk in keys(d.mappings) : can(regex("^[a-z][a-z0-9_]{0,31}$", mk))]) && length(distinct([for m in values(d.mappings) : coalesce(m.base_path, "(root)")])) == length(d.mappings))])}. Allowed: mapping keys match ^[a-z][a-z0-9_]{0,31}$ and each base_path (or the root) appears once per domain."
  }
}

variable "vpc_links" {
  description = "VPC links (V2) for private ELB and Cloud Map integrations, HTTP only, keyed by a stable key. Set exactly one of existing_id (reference a link) or network (create one, named <application>-<environment>-<name>-<key>, with its own security group). A created link's security group denies all ingress and allows egress only through egress_rules, each to a target security group on one TCP port."
  type = map(object({
    existing_id = optional(string, null)
    network = optional(object({
      vpc_id     = string
      subnet_ids = list(string)
    }), null)
    egress_rules = optional(map(object({
      security_group_id = string
      port              = number
      protocol          = optional(string, "tcp")
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.vpc_links) : can(regex("^[a-z][a-z0-9_]{0,31}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 128])
    error_message = "vpc_links keys must match ^[a-z][a-z0-9_]{0,31}$ and keep <application>-<environment>-<name>-<key> at most 128 characters. Invalid: ${jsonencode([for key in keys(var.vpc_links) : key if !(can(regex("^[a-z][a-z0-9_]{0,31}$", key)) && length("${var.application}-${var.environment}-${var.name}-${key}") <= 128)])}."
  }

  validation {
    condition     = var.api.protocol_type == "HTTP" || length(var.vpc_links) == 0
    error_message = "vpc_links has ${length(var.vpc_links)} entries on a WEBSOCKET API. Allowed: VPC links (V2) only with protocol_type HTTP."
  }

  validation {
    condition     = alltrue([for l in values(var.vpc_links) : (l.existing_id == null) != (l.network == null)])
    error_message = "vpc_links without exactly one of existing_id or network: ${jsonencode([for key, l in var.vpc_links : key if(l.existing_id == null) == (l.network == null)])}. Allowed: existing_id to reference a link, or network to create one, not both."
  }

  validation {
    condition = alltrue([
      for l in values(var.vpc_links) : l.network == null ? (l.existing_id == null ? true : can(regex("^[a-z0-9]{1,32}$", l.existing_id)) && length(l.egress_rules) == 0) : (
        can(regex("^vpc-[0-9a-f]{8,17}$", l.network.vpc_id))
        && length(l.network.subnet_ids) >= 1
        && alltrue([for s in l.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", s))])
        && length(l.egress_rules) > 0
      )
    ])
    error_message = "Invalid vpc_links: ${join(", ", [
      for key, l in var.vpc_links : key if !(l.network == null ? (l.existing_id == null ? true : can(regex("^[a-z0-9]{1,32}$", l.existing_id)) && length(l.egress_rules) == 0) : (
        can(regex("^vpc-[0-9a-f]{8,17}$", l.network.vpc_id))
        && length(l.network.subnet_ids) >= 1
        && alltrue([for s in l.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", s))])
        && length(l.egress_rules) > 0
      ))
    ])}. Allowed: existing_id is a VPC link ID (lowercase letters and digits) with no egress_rules; network has a vpc-... vpc_id, at least one subnet-... subnet ID, and at least one egress rule (the security group denies everything else)."
  }

  validation {
    condition = alltrue(flatten([
      for l in values(var.vpc_links) : [
        for r in values(l.egress_rules) : can(regex("^sg-[0-9a-f]{8,17}$", r.security_group_id)) && r.port >= 1 && r.port <= 65535 && floor(r.port) == r.port && r.protocol == "tcp"
      ]
    ]))
    error_message = "Invalid egress_rules: ${join(", ", flatten([for key, l in var.vpc_links : [for rk, r in l.egress_rules : "${key}.${rk} (${r.security_group_id}, ${r.protocol}/${r.port})" if !(can(regex("^sg-[0-9a-f]{8,17}$", r.security_group_id)) && r.port >= 1 && r.port <= 65535 && floor(r.port) == r.port && r.protocol == "tcp")]]))}. Allowed: security_group_id sg-..., port 1 to 65535, protocol tcp."
  }

  validation {
    condition     = alltrue(flatten([for l in values(var.vpc_links) : [for rk in keys(l.egress_rules) : can(regex("^[a-z][a-z0-9_]{0,31}$", rk))]]))
    error_message = "egress_rules keys must match ^[a-z][a-z0-9_]{0,31}$. Invalid: ${jsonencode(flatten([for key, l in var.vpc_links : [for rk in keys(l.egress_rules) : "${key}.${rk}" if !can(regex("^[a-z][a-z0-9_]{0,31}$", rk))]]))}."
  }
}

variable "websocket_models" {
  description = "WEBSOCKET request and response models keyed by the model name, which AWS requires to be alphanumeric. Routes reference them by key in request_models and response_models."
  type = map(object({
    content_type = string
    schema       = string
    description  = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.api.protocol_type == "WEBSOCKET" || length(var.websocket_models) == 0
    error_message = "websocket_models has ${length(var.websocket_models)} entries on an HTTP API. Allowed: models only with protocol_type WEBSOCKET."
  }

  validation {
    condition     = alltrue([for key, m in var.websocket_models : can(regex("^[a-z][a-z0-9]{0,31}$", key)) && length(m.content_type) > 0 && can(jsondecode(m.schema))])
    error_message = "Invalid websocket_models: ${jsonencode([for key, m in var.websocket_models : key if !(can(regex("^[a-z][a-z0-9]{0,31}$", key)) && length(m.content_type) > 0 && can(jsondecode(m.schema)))])}. Allowed: keys ^[a-z][a-z0-9]{0,31}$ (model names are alphanumeric), a non-empty content_type and a JSON schema string."
  }
}

variable "deployment" {
  description = "The manual deployment, created only when a stage has auto_deploy = false (every WEBSOCKET stage). The module redeploys when routes, integrations, authorizers, models or the API change; triggers adds caller keys to that hash."
  type = object({
    description = optional(string, null)
    triggers    = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = (var.deployment.description == null ? true : length(var.deployment.description) <= 1024) && !contains(keys(var.deployment.triggers), "module_configuration")
    error_message = "deployment.description must be at most 1024 characters (got ${var.deployment.description == null ? 0 : length(var.deployment.description)}) and deployment.triggers must not use the reserved key module_configuration (got keys ${jsonencode(keys(var.deployment.triggers))})."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys are <base>__<stage key>; the bases are http_5xx, http_4xx, latency_p99 and integration_latency_p99 on HTTP, and ws_integration_error, ws_execution_error and ws_client_error on WEBSOCKET."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition = alltrue([
      for key in keys(var.alarms.thresholds) : contains(local.alarm_keys, key)
    ])
    error_message = "Unknown alarms.thresholds keys: ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(local.alarm_keys, key)])}. Allowed: ${jsonencode(local.alarm_keys)}."
  }

  validation {
    condition = alltrue([
      for key in var.alarms.disabled : contains(local.alarm_keys, key)
    ])
    error_message = "Unknown alarms.disabled keys: ${jsonencode([for key in var.alarms.disabled : key if !contains(local.alarm_keys, key)])}. Allowed: ${jsonencode(local.alarm_keys)}."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN arn:<partition>:sns:<region>:<account>:<topic>."
  }
}
