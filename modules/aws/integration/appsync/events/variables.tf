variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits and _ -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. A change renames the API in place, and makes new roles and alarms."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits and _ -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 50
    error_message = "The name <application>-<environment>-<name> must be at most 50 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags, at most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/-]{1,128}$", key)) && try(can(regex("^[a-zA-Z0-9 _+=.:/@-]*$", value)) && length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / -, and values at most 256 letters, digits, spaces and _ + = . : / @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/-]{1,128}$", key)) && try(can(regex("^[a-zA-Z0-9 _+=.:/@-]*$", value)) && length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "authentication" {
  description = "Who may call the API, at least one entry. Each type at most once. type is iam (signed AWS requests), cognito (user_pool_id), oidc (issuer), lambda (function_arn) or api_key (you make the key by hand, see the README). client_ids limits cognito and oidc to these apps; leave it out and tokens of every app of the pool or issuer work. auth_ttl_ms and iat_ttl_ms limit the age of oidc tokens. cache_seconds keeps the answer of the function, up to 3600; 0, the default, asks it every time. token_pattern is a regular expression that the token must match first. create_permission = false leaves the permission on the function to you."
  type = list(object({
    type              = string
    user_pool_id      = optional(string, null)
    issuer            = optional(string, null)
    client_ids        = optional(list(string), [])
    auth_ttl_ms       = optional(number, null)
    iat_ttl_ms        = optional(number, null)
    function_arn      = optional(string, null)
    cache_seconds     = optional(number, 0)
    token_pattern     = optional(string, null)
    create_permission = optional(bool, true)
  }))
  default  = [{ type = "iam" }]
  nullable = false

  validation {
    condition     = length(var.authentication) >= 1 && length(var.authentication) <= 50
    error_message = "authentication needs 1 to 50 entries. Got ${length(var.authentication)}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(contains(["api_key", "iam", "cognito", "oidc", "lambda"], item.type), false)])
    error_message = "authentication[*].type must be api_key, iam, cognito, oidc or lambda. Got ${join(", ", [for item in var.authentication : try(coalesce(item.type, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try((item.type == "cognito") == (item.user_pool_id != null) && (item.type == "oidc") == (item.issuer != null) && (item.type == "lambda") == (item.function_arn != null), false)])
    error_message = "authentication needs user_pool_id exactly for cognito, issuer exactly for oidc, and function_arn exactly for lambda."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(length(item.client_ids) == 0 || contains(["cognito", "oidc"], item.type), false) && try(alltrue([for id in item.client_ids : can(regex("^[A-Za-z0-9._:/@-]+$", id))]), false)])
    error_message = "authentication[*].client_ids is only for cognito and oidc, and each ID has only letters, digits and . _ : / @ -."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.user_pool_id == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+_[0-9A-Za-z]+$", item.user_pool_id)), false)])
    error_message = "authentication[*].user_pool_id must be the ID of a user pool, such as us-east-1_AbCdEf123. Got ${join(", ", [for item in var.authentication : try(coalesce(item.user_pool_id, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.issuer == null || can(regex("^https://[^\\s]+$", item.issuer)), false)])
    error_message = "authentication[*].issuer must start with https://. Got ${join(", ", [for item in var.authentication : try(coalesce(item.issuer, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(alltrue([for ttl in [item.auth_ttl_ms, item.iat_ttl_ms] : ttl == null || try(item.type == "oidc" && ttl >= 1 && floor(ttl) == ttl, false)]), false)])
    error_message = "authentication[*].auth_ttl_ms and iat_ttl_ms are whole milliseconds from 1, and only for oidc."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.function_arn == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", item.function_arn)), false)])
    error_message = "authentication[*].function_arn must be the ARN of a Lambda function. Got ${join(", ", [for item in var.authentication : try(coalesce(item.function_arn, "null"), "null")])}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.cache_seconds >= 0 && item.cache_seconds <= 3600 && floor(item.cache_seconds) == item.cache_seconds, false)])
    error_message = "authentication[*].cache_seconds must be a whole number from 0 to 3600. Got ${join(", ", [for item in var.authentication : try(tostring(item.cache_seconds), "null")])}."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.token_pattern == null || (item.type == "lambda" && can(regexall(item.token_pattern, "")) && length(item.token_pattern) >= 1), false)])
    error_message = "authentication[*].token_pattern must be a regular expression, and only for lambda."
  }

  validation {
    condition     = alltrue([for item in var.authentication : try(item.create_permission || item.type == "lambda", false)])
    error_message = "authentication[*].create_permission = false works only with lambda."
  }

  validation {
    condition     = length(distinct([for item in var.authentication : item.type])) == length(var.authentication)
    error_message = "authentication takes each type once: connect_with, publish_with and subscribe_with only name a type. Got ${join(", ", [for item in var.authentication : try(coalesce(item.type, "null"), "null")])}."
  }
}

variable "connect_with" {
  description = "Which types of authentication may open a WebSocket. Null is every type in authentication."
  type        = set(string)
  default     = null

  validation {
    condition     = var.connect_with == null || try(length(var.connect_with) > 0 && length(setsubtract(var.connect_with, [for item in var.authentication : item.type])) == 0, false)
    error_message = "connect_with needs at least one type, and each must be in authentication. Got ${try(join(", ", var.connect_with), "null")}."
  }
}

variable "publish_with" {
  description = "Which types of authentication may send events, unless a channel says something else. Null is every type in authentication."
  type        = set(string)
  default     = null

  validation {
    condition     = var.publish_with == null || try(length(var.publish_with) > 0 && length(setsubtract(var.publish_with, [for item in var.authentication : item.type])) == 0, false)
    error_message = "publish_with needs at least one type, and each must be in authentication. Got ${try(join(", ", var.publish_with), "null")}."
  }
}

variable "subscribe_with" {
  description = "Which types of authentication may receive events, unless a channel says something else. Null is every type in authentication."
  type        = set(string)
  default     = null

  validation {
    condition     = var.subscribe_with == null || try(length(var.subscribe_with) > 0 && length(setsubtract(var.subscribe_with, [for item in var.authentication : item.type])) == 0, false)
    error_message = "subscribe_with needs at least one type, and each must be in authentication. Got ${try(join(", ", var.subscribe_with), "null")}."
  }
}

variable "channels" {
  description = "Channel namespaces, by name: the first part of a channel, so chat has /chat/room-1 and all others below /chat. code is JavaScript for APPSYNC_JS with onPublish, onSubscribe or both. on_publish and on_subscribe connect a label of data_sources: direct = true sends the events straight to a lambda source without code, and wait = false does not wait for its answer. publish_with and subscribe_with replace the general ones."
  type = map(object({
    code           = optional(string, null)
    publish_with   = optional(set(string), null)
    subscribe_with = optional(set(string), null)
    on_publish     = optional(object({ data_source = string, direct = optional(bool, false), wait = optional(bool, true) }), null)
    on_subscribe   = optional(object({ data_source = string, direct = optional(bool, false), wait = optional(bool, true) }), null)
  }))
  nullable = false

  validation {
    condition     = length(var.channels) >= 1
    error_message = "channels needs at least one entry, such as { default = {} }. Without one, nobody can publish."
  }

  validation {
    condition     = alltrue([for label, item in var.channels : try(can(regex("^[A-Za-z0-9]([A-Za-z0-9-]{0,48}[A-Za-z0-9])?$", label)) && item != null, false)])
    error_message = "channels names must be 1 to 50 letters, digits and -, not start or end with -, and entries must not be null: use {} for the defaults. Wrong: ${join(", ", [for label, item in var.channels : label if !try(can(regex("^[A-Za-z0-9]([A-Za-z0-9-]{0,48}[A-Za-z0-9])?$", label)) && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.channels : try(item.code == null || (length(item.code) >= 1 && length(item.code) <= 32768), false)])
    error_message = "channels[*].code must have 1 to 32,768 characters. Wrong: ${join(", ", [for label, item in var.channels : label if !try(item.code == null || (length(item.code) >= 1 && length(item.code) <= 32768), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.channels : try(alltrue([for types in [item.publish_with, item.subscribe_with] : types == null || try(length(types) > 0 && length(setsubtract(types, [for entry in var.authentication : entry.type])) == 0, false)]), false)])
    error_message = "channels[*].publish_with and subscribe_with need at least one type, and each must be in authentication. Wrong: ${join(", ", [for label, item in var.channels : label if !try(alltrue([for types in [item.publish_with, item.subscribe_with] : types == null || try(length(types) > 0 && length(setsubtract(types, [for entry in var.authentication : entry.type])) == 0, false)]), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.channels : try(alltrue([for handler in [item.on_publish, item.on_subscribe] : handler == null || try(contains(keys(var.data_sources), handler.data_source), false)]), false)])
    error_message = "channels[*].on_publish and on_subscribe need data_source, a label of data_sources. Wrong: ${join(", ", [for label, item in var.channels : label if !try(alltrue([for handler in [item.on_publish, item.on_subscribe] : handler == null || try(contains(keys(var.data_sources), handler.data_source), false)]), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.channels : try(alltrue([for handler in [item.on_publish, item.on_subscribe] : handler == null || try(handler.direct ? var.data_sources[handler.data_source].lambda != null : item.code != null && handler.wait, false)]), false)])
    error_message = "channels[*].on_publish and on_subscribe need code, or direct = true with a lambda source. wait = false works only with direct = true. Wrong: ${join(", ", [for label, item in var.channels : label if !try(alltrue([for handler in [item.on_publish, item.on_subscribe] : handler == null || try(handler.direct ? var.data_sources[handler.data_source].lambda != null : item.code != null && handler.wait, false)]), false)])}."
  }
}

variable "data_sources" {
  description = "What the handlers of the channels can use, by label. Set exactly one of: dynamodb (read_only = true allows no changes; kms_key_arn is the key of the table, which database/dynamodb uses by default), lambda, aurora (Data API with a secret of yours; secret_kms_key_arn when your own key encrypts the secret), eventbridge, opensearch, http (sign = { service, actions, resource_arns } signs calls to an AWS API), bedrock. The module makes a role for each one with rights only for these ARNs. managed_policy_arns adds rights, and role = { arn } uses your own role."
  type = map(object({
    description = optional(string, null)
    dynamodb    = optional(object({ table_arn = string, read_only = optional(bool, false), kms_key_arn = optional(string, null) }), null)
    lambda      = optional(object({ function_arn = string }), null)
    eventbridge = optional(object({ event_bus_arn = string }), null)
    opensearch  = optional(object({ domain_arn = string, endpoint = string }), null)
    bedrock     = optional(object({ model_arns = list(string), guardrail_arns = optional(list(string), []), guardrail_kms_key_arn = optional(string, null) }), null)
    aurora = optional(object({
      cluster_arn        = string
      secret_arn         = string
      secret_kms_key_arn = optional(string, null)
      database           = optional(string, null)
      schema             = optional(string, null)
    }), null)
    http = optional(object({
      endpoint = string
      sign = optional(object({
        service       = string
        region        = optional(string, null)
        actions       = list(string)
        resource_arns = list(string)
      }), null)
    }), null)
    role                = optional(object({ arn = string }), null)
    managed_policy_arns = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(can(regex("^[A-Za-z_][A-Za-z0-9_]{0,63}$", label)) && item != null, false)])
    error_message = "data_sources labels start with a letter or _ and have only letters, digits and _, at most 64, and entries must not be null. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(can(regex("^[A-Za-z_][A-Za-z0-9_]{0,63}$", label)) && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try((item.dynamodb == null ? 0 : 1) + (item.lambda == null ? 0 : 1) + (item.aurora == null ? 0 : 1) + (item.eventbridge == null ? 0 : 1) + (item.opensearch == null ? 0 : 1) + (item.http == null ? 0 : 1) + (item.bedrock == null ? 0 : 1) == 1, false)])
    error_message = "data_sources[*] needs exactly one of dynamodb, lambda, aurora, eventbridge, opensearch, http, bedrock. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try((item.dynamodb == null ? 0 : 1) + (item.lambda == null ? 0 : 1) + (item.aurora == null ? 0 : 1) + (item.eventbridge == null ? 0 : 1) + (item.opensearch == null ? 0 : 1) + (item.http == null ? 0 : 1) + (item.bedrock == null ? 0 : 1) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.dynamodb == null || (can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", item.dynamodb.table_arn)) && (item.dynamodb.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.dynamodb.kms_key_arn)))), false)])
    error_message = "data_sources[*].dynamodb.table_arn must be the ARN of a table, and kms_key_arn the ARN of a KMS key. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.dynamodb == null || (can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", item.dynamodb.table_arn)) && (item.dynamodb.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.dynamodb.kms_key_arn)))), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", item.lambda.function_arn)), false)])
    error_message = "data_sources[*].lambda.function_arn must be the ARN of a Lambda function. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", item.lambda.function_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.aurora == null || (can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster:[A-Za-z0-9-]+$", item.aurora.cluster_arn)) && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", item.aurora.secret_arn)) && (item.aurora.secret_kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.aurora.secret_kms_key_arn)))), false)])
    error_message = "data_sources[*].aurora needs the ARN of an Aurora cluster and of a secret, and secret_kms_key_arn is the ARN of a KMS key. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.aurora == null || (can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster:[A-Za-z0-9-]+$", item.aurora.cluster_arn)) && can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", item.aurora.secret_arn)) && (item.aurora.secret_kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", item.aurora.secret_kms_key_arn)))), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.eventbridge == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/.+$", item.eventbridge.event_bus_arn)), false)])
    error_message = "data_sources[*].eventbridge.event_bus_arn must be the ARN of an event bus. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.eventbridge == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/.+$", item.eventbridge.event_bus_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.opensearch == null || (can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]+$", item.opensearch.domain_arn)) && can(regex("^https://[^\\s/]+/?$", item.opensearch.endpoint))), false)])
    error_message = "data_sources[*].opensearch needs the ARN of an OpenSearch domain, and an endpoint that starts with https://. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.opensearch == null || (can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]+$", item.opensearch.domain_arn)) && can(regex("^https://[^\\s/]+/?$", item.opensearch.endpoint))), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.http == null || can(regex("^https://[^\\s/]+/?$", item.http.endpoint)), false)])
    error_message = "data_sources[*].http.endpoint must be https:// and a host, without a path. The path belongs in the code. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.http == null || can(regex("^https://[^\\s/]+/?$", item.http.endpoint)), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(try(item.http.sign, null) == null || (can(regex("^[a-z0-9-]+$", item.http.sign.service)) && (item.http.sign.region == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", item.http.sign.region))) && length(item.http.sign.actions) > 0 && alltrue([for action in item.http.sign.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && length(item.http.sign.resource_arns) > 0 && alltrue([for arn in item.http.sign.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:.*$", arn))])), false)])
    error_message = "data_sources[*].http.sign needs service, such as states, at least one exact action, such as states:StartExecution, and at least one ARN in resource_arns. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(try(item.http.sign, null) == null || (can(regex("^[a-z0-9-]+$", item.http.sign.service)) && (item.http.sign.region == null || can(regex("^[a-z]{2,}(-[a-z]+)+-[0-9]+$", item.http.sign.region))) && length(item.http.sign.actions) > 0 && alltrue([for action in item.http.sign.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) && length(item.http.sign.resource_arns) > 0 && alltrue([for arn in item.http.sign.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:.*$", arn))])), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try(item.bedrock == null || (length(item.bedrock.model_arns) > 0 && alltrue([for arn in item.bedrock.model_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9*-]*:([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/.+$", arn))]) && alltrue([for arn in item.bedrock.guardrail_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:guardrail/.+$", arn))])), false)])
    error_message = "data_sources[*].bedrock.model_arns needs at least one ARN of a foundation model or inference profile, and guardrail_arns takes ARNs of guardrails. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try(item.bedrock == null || (length(item.bedrock.model_arns) > 0 && alltrue([for arn in item.bedrock.model_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9*-]*:([0-9]{12})?:(foundation-model|inference-profile|application-inference-profile)/.+$", arn))]) && alltrue([for arn in item.bedrock.guardrail_arns : can(regex("^arn:aws[a-z-]*:bedrock:[a-z0-9-]+:[0-9]{12}:guardrail/.+$", arn))])), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.data_sources : try((item.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0)) && (!(item.http != null && try(item.http.sign, null) == null) || (item.role == null && length(item.managed_policy_arns) == 0)), false)])
    error_message = "data_sources[*].role.arn must be the ARN of an IAM role, managed_policy_arns is only for the role that the module makes, and http without sign uses no role. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try((item.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0)) && (!(item.http != null && try(item.http.sign, null) == null) || (item.role == null && length(item.managed_policy_arns) == 0)), false)])}."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for every role that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|aws):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "web_acl" {
  description = "Your AWS WAF web ACL for the API, as { arn }. It must be regional and in the same Region. Null for none. Do not set it when the association_arns of network/waf already has this API."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.web_acl == null || can(regex("^arn:aws[a-z-]*:wafv2:[a-z0-9-]+:[0-9]{12}:regional/webacl/.+$", var.web_acl.arn))
    error_message = "web_acl.arn must be the ARN of a regional web ACL. Got \"${try(coalesce(var.web_acl.arn, "null"), "null")}\"."
  }
}

variable "domain" {
  description = "Your own domain name, with a certificate of ACM in us-east-1. A name such as *.example.com works too. You make the DNS record with the outputs domain_target and domain_zone_id. A change of name or certificate_arn replaces the domain."
  type        = object({ name = string, certificate_arn = string })
  default     = null

  validation {
    condition     = var.domain == null || try(can(regex("^(\\*\\.)?([a-z0-9-]+\\.)+[a-z0-9-]+$", var.domain.name)) && length(var.domain.name) <= 253, false)
    error_message = "domain.name must be a domain in lowercase, such as api.example.com or *.example.com. Got \"${try(coalesce(var.domain.name, "null"), "null")}\"."
  }

  validation {
    condition     = var.domain == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/.+$", var.domain.certificate_arn))
    error_message = "domain.certificate_arn must be the ARN of an ACM certificate in us-east-1, also when the API is in another Region. Got \"${try(coalesce(var.domain.certificate_arn, "null"), "null")}\"."
  }
}

variable "encryption" {
  description = "Encryption of the log group of api_logs: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AppSync itself takes no key of yours."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key for the log group, in the same account and Region. Needed only when api_logs.create is true and encryption is customer_key. Its policy must allow CloudWatch Logs. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.api_logs.create && var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when api_logs.create is true and encryption is customer_key. Got api_logs.create ${var.api_logs.create}, encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "api_logs" {
  description = "Logs of requests and code to CloudWatch Logs, off by default: set create = true. level is NONE, ERROR, INFO, DEBUG or ALL. ALL also logs data, which can be personal. retention_in_days is 3. The module makes the role that writes them, with managed_policy_arns, or uses your own in role."
  type = object({
    create              = optional(bool, false)
    level               = optional(string, "ERROR")
    retention_in_days   = optional(number, 3)
    role                = optional(object({ arn = string }), null)
    managed_policy_arns = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["NONE", "ERROR", "INFO", "DEBUG", "ALL"], var.api_logs.level)
    error_message = "api_logs.level must be NONE, ERROR, INFO, DEBUG or ALL. Got \"${var.api_logs.level}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.api_logs.retention_in_days)
    error_message = "api_logs.retention_in_days must be 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.api_logs.retention_in_days}."
  }

  validation {
    condition     = var.api_logs.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.api_logs.role.arn)) && length(var.api_logs.managed_policy_arns) == 0)
    error_message = "api_logs.role.arn must be the ARN of an IAM role, and managed_policy_arns is only for the role that the module makes."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. disabled skips single keys and thresholds changes them. Keys: client_errors, connection_errors, dropped_messages, failed_events, latency, server_errors. client_errors exists only with an entry in thresholds, because only you know what is normal."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["client_errors", "connection_errors", "dropped_messages", "failed_events", "latency", "server_errors"])) == 0 && alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.disabled and thresholds take the keys client_errors, connection_errors, dropped_messages, failed_events, latency, server_errors, and thresholds must be greater than 0. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}

variable "alerts" {
  description = "Messages about changes to this API, by label, to an SNS topic. None by default. events: deleted, settings_changed, channels_changed and keys_changed. They come from CloudTrail, so the account needs a trail. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "settings_changed", "keys_changed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, item in var.alerts : try(can(regex("^[a-z][a-z0-9_-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-events-${label}") <= 64 && item != null, false)])
    error_message = "alerts labels start with a lowercase letter and have only lowercase letters, digits, _ and -, <application>-<environment>-<name>-events-<label> is at most 64 characters, and entries must not be null. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(can(regex("^[a-z][a-z0-9_-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-events-${label}") <= 64 && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.alerts : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.alerts : try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "channels_changed", "keys_changed"])) == 0, false)])
    error_message = "alerts[*].events takes deleted, settings_changed, channels_changed and keys_changed, at least one. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "channels_changed", "keys_changed"])) == 0, false)])}."
  }
}
