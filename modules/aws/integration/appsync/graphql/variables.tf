variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits and _ . -. Got \"${var.application}\"."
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
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 128
    error_message = "The name <application>-<environment>-<name> must be at most 128 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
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

variable "schema" {
  description = "The GraphQL schema as text, such as file(\"$${path.module}/schema.graphql\"). At most 1 MB. Needed unless merged_api is set."
  type        = string
  default     = null

  validation {
    condition     = (var.schema == null) == (var.merged_api != null)
    error_message = "schema is needed for a normal API, and not allowed with merged_api, which takes the schemas of its sources."
  }

  validation {
    condition     = var.schema == null || try(length(trimspace(var.schema)) > 0 && length(var.schema) <= 1048576, false)
    error_message = "schema must not be empty and at most 1,048,576 characters. Got ${try(length(var.schema), 0)}."
  }
}

variable "authentication" {
  description = "Who may call the API, at least one entry. The first one is the default for every field, the others need a directive in the schema, such as @aws_iam. type is iam (signed AWS requests), cognito (user_pool_id), oidc (issuer), lambda (function_arn) or api_key (you make the key by hand, see the README). client_ids limits cognito and oidc to these apps; leave it out and tokens of every app of the pool or issuer work. allow_by_default = false refuses Cognito users on every field without @aws_auth, and works only in the first entry. auth_ttl_ms and iat_ttl_ms limit the age of oidc tokens. cache_seconds keeps the answer of the function, up to 3600; 0, the default, asks it every time. token_pattern is a regular expression that the token must match first. create_permission = false leaves the permission on the function to you."
  type = list(object({
    type              = string
    user_pool_id      = optional(string, null)
    allow_by_default  = optional(bool, true)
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
    condition     = length(distinct([for item in var.authentication : try(contains(["cognito", "oidc"], item.type), false) ? "${item.type} ${coalesce(item.user_pool_id, item.issuer, "none")}" : try(coalesce(item.type, "null"), "null")])) == length(var.authentication)
    error_message = "authentication takes iam, lambda and api_key once each, and no user pool or issuer twice (AWS rule)."
  }

  validation {
    condition     = alltrue([for index, item in var.authentication : try(item.allow_by_default || (index == 0 && item.type == "cognito"), false)])
    error_message = "authentication[*].allow_by_default = false works only in the first entry and with cognito."
  }
}

variable "public_access" {
  description = "false: a private API, reachable only through a VPC endpoint for appsync-api. true: reachable from the internet, still only with authentication. A change replaces the API, with a new ID and address."
  type        = bool
  default     = false
  nullable    = false
}

variable "introspection" {
  description = "Lets callers read the whole schema through the API. Useful in development, off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "query_depth_limit" {
  description = "How many levels deep a query may be, 1 to 75. 0 is no limit."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.query_depth_limit >= 0 && var.query_depth_limit <= 75 && floor(var.query_depth_limit) == var.query_depth_limit
    error_message = "query_depth_limit must be a whole number from 0 to 75. Got ${var.query_depth_limit}."
  }
}

variable "resolver_count_limit" {
  description = "How many resolvers one request may run, 1 to 10000. 0 is the limit of AWS, 10000."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.resolver_count_limit >= 0 && var.resolver_count_limit <= 10000 && floor(var.resolver_count_limit) == var.resolver_count_limit
    error_message = "resolver_count_limit must be a whole number from 0 to 10000. Got ${var.resolver_count_limit}."
  }
}

variable "data_sources" {
  description = "What the resolvers can use, by label. Set exactly one of: dynamodb (read_only = true allows no changes; kms_key_arn is the key of the table, which database/dynamodb uses by default), lambda, aurora (Data API with a secret of yours; secret_kms_key_arn when your own key encrypts the secret), eventbridge, opensearch, http (sign = { service, actions, resource_arns } signs calls to an AWS API), bedrock, or none = true for a resolver that only runs code. The module makes a role for each one with rights only for these ARNs. managed_policy_arns adds rights, and role = { arn } uses your own role."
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
    none                = optional(bool, false)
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
    condition     = alltrue([for label, item in var.data_sources : try((item.dynamodb == null ? 0 : 1) + (item.lambda == null ? 0 : 1) + (item.aurora == null ? 0 : 1) + (item.eventbridge == null ? 0 : 1) + (item.opensearch == null ? 0 : 1) + (item.http == null ? 0 : 1) + (item.bedrock == null ? 0 : 1) + (item.none ? 1 : 0) == 1, false)])
    error_message = "data_sources[*] needs exactly one of dynamodb, lambda, aurora, eventbridge, opensearch, http, bedrock and none = true. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try((item.dynamodb == null ? 0 : 1) + (item.lambda == null ? 0 : 1) + (item.aurora == null ? 0 : 1) + (item.eventbridge == null ? 0 : 1) + (item.opensearch == null ? 0 : 1) + (item.http == null ? 0 : 1) + (item.bedrock == null ? 0 : 1) + (item.none ? 1 : 0) == 1, false)])}."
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
    condition     = alltrue([for label, item in var.data_sources : try((item.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0)) && (!(item.none || (item.http != null && try(item.http.sign, null) == null)) || (item.role == null && length(item.managed_policy_arns) == 0)), false)])
    error_message = "data_sources[*].role.arn must be the ARN of an IAM role, managed_policy_arns is only for the role that the module makes, and none and http without sign use no role. Wrong: ${join(", ", [for label, item in var.data_sources : label if !try((item.role == null || (can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", item.role.arn)) && length(item.managed_policy_arns) == 0)) && (!(item.none || (item.http != null && try(item.http.sign, null) == null)) || (item.role == null && length(item.managed_policy_arns) == 0)), false)])}."
  }

  validation {
    condition     = var.merged_api == null || length(var.data_sources) == 0
    error_message = "data_sources, functions and resolvers are not allowed with merged_api. They belong to the source APIs."
  }
}

variable "functions" {
  description = "Steps for resolvers with more than one step, by name. data_source is a label of data_sources. code is JavaScript for APPSYNC_JS; leave it out only for a lambda source, which then gets the whole request. max_batch_size, 1 to 2000, sends requests to a lambda source in groups."
  type = map(object({
    data_source    = string
    code           = optional(string, null)
    description    = optional(string, null)
    max_batch_size = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, item in var.functions : try(can(regex("^[A-Za-z_][A-Za-z0-9_]{0,63}$", label)) && item != null, false)])
    error_message = "functions names start with a letter or _ and have only letters, digits and _, at most 64, and entries must not be null. Wrong: ${join(", ", [for label, item in var.functions : label if !try(can(regex("^[A-Za-z_][A-Za-z0-9_]{0,63}$", label)) && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.functions : try(contains(keys(var.data_sources), item.data_source), false)])
    error_message = "functions[*].data_source must be a label of data_sources. Wrong: ${join(", ", [for label, item in var.functions : label if !try(contains(keys(var.data_sources), item.data_source), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.functions : try(item.code != null ? length(item.code) >= 1 && length(item.code) <= 32768 : var.data_sources[item.data_source].lambda != null, false)])
    error_message = "functions[*].code must have 1 to 32,768 characters. It can be left out only for a lambda source. Wrong: ${join(", ", [for label, item in var.functions : label if !try(item.code != null ? length(item.code) >= 1 && length(item.code) <= 32768 : var.data_sources[item.data_source].lambda != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.functions : try(item.max_batch_size == null || (item.max_batch_size >= 1 && item.max_batch_size <= 2000 && floor(item.max_batch_size) == item.max_batch_size && var.data_sources[item.data_source].lambda != null), false)])
    error_message = "functions[*].max_batch_size must be a whole number from 1 to 2000, and works only with a lambda source. Wrong: ${join(", ", [for label, item in var.functions : label if !try(item.max_batch_size == null || (item.max_batch_size >= 1 && item.max_batch_size <= 2000 && floor(item.max_batch_size) == item.max_batch_size && var.data_sources[item.data_source].lambda != null), false)])}."
  }
}

variable "resolvers" {
  description = "How each field gets its data, by \"Type.field\", such as \"Query.getOrder\". Set data_source for one step, or functions, a list of 1 to 10 names, for several in this order. code is JavaScript for APPSYNC_JS. It can be left out for a lambda source, and for functions: then the result of the last one is the answer. cache = { ttl_seconds, keys } keeps the answer, and needs the input cache. Without keys, AWS uses the arguments, the source and the identity. Your own keys replace all three, so they must have $context.identity, or one person gets the answer of another. without_full_identity = true allows other keys, for data that is the same for everybody."
  type = map(object({
    data_source    = optional(string, null)
    functions      = optional(list(string), [])
    code           = optional(string, null)
    max_batch_size = optional(number, null)
    cache = optional(object({
      ttl_seconds           = number
      keys                  = optional(set(string), [])
      without_full_identity = optional(bool, false)
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, item in var.resolvers : try(can(regex("^[A-Za-z_][A-Za-z0-9_]*\\.[A-Za-z_][A-Za-z0-9_]*$", label)) && item != null, false)])
    error_message = "resolvers keys must look like Query.getOrder, and entries must not be null. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try(can(regex("^[A-Za-z_][A-Za-z0-9_]*\\.[A-Za-z_][A-Za-z0-9_]*$", label)) && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try((can(regex("\\btype\\s+${split(".", label)[0]}\\b", var.schema)) && can(regex("\\b${split(".", label)[1]}\\s*[(:]", var.schema))), false)])
    error_message = "resolvers keys must name a type and a field of schema. A merged_api has no resolvers of its own. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try((can(regex("\\btype\\s+${split(".", label)[0]}\\b", var.schema)) && can(regex("\\b${split(".", label)[1]}\\s*[(:]", var.schema))), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try((item.data_source != null) != (length(item.functions) > 0) && (item.data_source == null || contains(keys(var.data_sources), coalesce(item.data_source, "-"))) && length(item.functions) <= 10 && length(setsubtract(item.functions, keys(var.functions))) == 0, false)])
    error_message = "resolvers[*] needs either data_source, a label of data_sources, or functions, 1 to 10 names of functions. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try((item.data_source != null) != (length(item.functions) > 0) && (item.data_source == null || contains(keys(var.data_sources), coalesce(item.data_source, "-"))) && length(item.functions) <= 10 && length(setsubtract(item.functions, keys(var.functions))) == 0, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try(item.code != null ? length(item.code) >= 1 && length(item.code) <= 32768 : item.data_source == null || var.data_sources[item.data_source].lambda != null, false)])
    error_message = "resolvers[*].code must have 1 to 32,768 characters. It can be left out only for a lambda source and for functions. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try(item.code != null ? length(item.code) >= 1 && length(item.code) <= 32768 : item.data_source == null || var.data_sources[item.data_source].lambda != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try(item.max_batch_size == null || (item.max_batch_size >= 1 && item.max_batch_size <= 2000 && floor(item.max_batch_size) == item.max_batch_size && var.data_sources[item.data_source].lambda != null), false)])
    error_message = "resolvers[*].max_batch_size must be a whole number from 1 to 2000, and works only with a lambda source. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try(item.max_batch_size == null || (item.max_batch_size >= 1 && item.max_batch_size <= 2000 && floor(item.max_batch_size) == item.max_batch_size && var.data_sources[item.data_source].lambda != null), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try(item.cache == null || (var.cache.behavior == "PER_RESOLVER_CACHING" && item.cache.ttl_seconds >= 1 && item.cache.ttl_seconds <= 3600 && floor(item.cache.ttl_seconds) == item.cache.ttl_seconds && length(item.cache.keys) <= 25 && alltrue([for key in item.cache.keys : can(regex("^\\$context\\.(arguments|source|identity)(\\.|$)", key))])), false)])
    error_message = "resolvers[*].cache needs the input cache with PER_RESOLVER_CACHING, ttl_seconds from 1 to 3600, and at most 25 keys that start with $context.arguments, $context.source or $context.identity. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try(item.cache == null || (var.cache.behavior == "PER_RESOLVER_CACHING" && item.cache.ttl_seconds >= 1 && item.cache.ttl_seconds <= 3600 && floor(item.cache.ttl_seconds) == item.cache.ttl_seconds && length(item.cache.keys) <= 25 && alltrue([for key in item.cache.keys : can(regex("^\\$context\\.(arguments|source|identity)(\\.|$)", key))])), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.resolvers : try(item.cache == null || length(item.cache.keys) == 0 || contains(item.cache.keys, "$context.identity") || item.cache.without_full_identity, false)])
    error_message = "resolvers[*].cache.keys need $context.identity, or one person can get the answer of another. Set without_full_identity = true only for data that is the same for everybody, or when a part of the identity is enough. Wrong: ${join(", ", [for label, item in var.resolvers : label if !try(item.cache == null || length(item.cache.keys) == 0 || contains(item.cache.keys, "$context.identity") || item.cache.without_full_identity, false)])}."
  }
}

variable "cache" {
  description = "Cache for answers, off by default, because AWS charges for each hour. type is the size: SMALL, MEDIUM, LARGE, XLARGE, LARGE_2X, LARGE_4X, LARGE_8X or LARGE_12X. behavior: PER_RESOLVER_CACHING keeps only resolvers with a cache of their own, FULL_REQUEST_CACHING keeps every resolver, OPERATION_LEVEL_CACHING keeps whole answers. It is always encrypted."
  type = object({
    type        = optional(string, "SMALL")
    behavior    = optional(string, "PER_RESOLVER_CACHING")
    ttl_seconds = optional(number, 300)
  })
  default = null

  validation {
    condition     = var.cache == null || try(contains(["SMALL", "MEDIUM", "LARGE", "XLARGE", "LARGE_2X", "LARGE_4X", "LARGE_8X", "LARGE_12X"], var.cache.type) && contains(["PER_RESOLVER_CACHING", "FULL_REQUEST_CACHING", "OPERATION_LEVEL_CACHING"], var.cache.behavior), false)
    error_message = "cache.type must be SMALL, MEDIUM, LARGE, XLARGE, LARGE_2X, LARGE_4X, LARGE_8X or LARGE_12X, and behavior PER_RESOLVER_CACHING, FULL_REQUEST_CACHING or OPERATION_LEVEL_CACHING. Got ${jsonencode(var.cache)}."
  }

  validation {
    condition     = var.cache == null || try(var.cache.ttl_seconds >= 1 && var.cache.ttl_seconds <= 3600 && floor(var.cache.ttl_seconds) == var.cache.ttl_seconds, false)
    error_message = "cache.ttl_seconds must be a whole number from 1 to 3600. Got ${try(tostring(var.cache.ttl_seconds), "null")}."
  }
}

variable "merged_api" {
  description = "Joins 1 or more other GraphQL APIs into this one, which then has no schema, data source, function or resolver of its own. sources: label to { api_arn }, the output ready_arn of each API. An API of another account must be shared through RAM first. auto_merge = false waits for you to merge each change by hand. The module makes the role that reads the sources, with managed_policy_arns, or uses your own in role. A change between a normal and a merged API replaces it."
  type = object({
    sources = map(object({
      api_arn     = string
      description = optional(string, null)
      auto_merge  = optional(bool, true)
    }))
    role                = optional(object({ arn = string }), null)
    managed_policy_arns = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.merged_api == null || try(length(var.merged_api.sources) >= 1 && alltrue([for label, source in var.merged_api.sources : can(regex("^[a-z][a-z0-9_-]*$", label)) && source != null]), false)
    error_message = "merged_api.sources needs at least one entry, labels start with a lowercase letter and have only lowercase letters, digits, _ and -, and entries must not be null. Got ${try(join(", ", keys(var.merged_api.sources)), "null")}."
  }

  validation {
    condition     = var.merged_api == null || try(alltrue([for source in values(var.merged_api.sources) : can(regex("^arn:aws[a-z-]*:appsync:[a-z0-9-]+:[0-9]{12}:apis/[a-z0-9]+$", source.api_arn))]), false)
    error_message = "merged_api.sources[*].api_arn must be the ARN of a GraphQL API. Got ${try(jsonencode({ for label, source in var.merged_api.sources : label => source.api_arn }), "null")}."
  }

  validation {
    condition     = try(var.merged_api.role, null) == null || try(can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.merged_api.role.arn)) && length(var.merged_api.managed_policy_arns) == 0, false)
    error_message = "merged_api.role.arn must be the ARN of an IAM role, and managed_policy_arns is only for the role that the module makes."
  }
}

variable "xray_tracing" {
  description = "Sends traces to AWS X-Ray, which show how long each resolver takes. Off by default, because X-Ray costs money for each trace."
  type        = bool
  default     = false
  nullable    = false
}

variable "enhanced_metrics" {
  description = "More CloudWatch metrics for each of these: resolvers, data_sources and operations. None by default, because AWS charges for each metric."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(setsubtract(var.enhanced_metrics, ["resolvers", "data_sources", "operations"])) == 0
    error_message = "enhanced_metrics takes resolvers, data_sources and operations. Got ${join(", ", var.enhanced_metrics)}."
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
  description = "Your own domain name, with a certificate of ACM in us-east-1. A name such as *.example.com works too. You make the DNS record with the outputs domain_target and domain_zone_id. It needs public_access = true. A change of name or certificate_arn replaces the domain."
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

  validation {
    condition     = var.domain == null || var.public_access
    error_message = "domain needs public_access = true: AWS does not take a private API for a domain."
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
  description = "Logs of requests and code to CloudWatch Logs, off by default: set create = true. level is NONE, ERROR, INFO, DEBUG or ALL. full_messages = true also logs headers, queries and data, which can be personal. retention_in_days is 3. The module makes the role that writes them, with managed_policy_arns, or uses your own in role."
  type = object({
    create              = optional(bool, false)
    level               = optional(string, "ERROR")
    full_messages       = optional(bool, false)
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
  description = "CloudWatch alarms, off by default: set create = true. disabled skips single keys and thresholds changes them. Keys: client_errors, connection_errors, dropped_messages, latency, server_errors. client_errors exists only with an entry in thresholds, because only you know what is normal."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["client_errors", "connection_errors", "dropped_messages", "latency", "server_errors"])) == 0 && alltrue([for value in values(var.alarms.thresholds) : try(value > 0, false)])
    error_message = "alarms.disabled and thresholds take the keys client_errors, connection_errors, dropped_messages, latency, server_errors, and thresholds must be greater than 0. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }
}

variable "alerts" {
  description = "Messages about changes to this API, by label, to an SNS topic. None by default. events: deleted, settings_changed, schema_changed, resolvers_changed and keys_changed. They come from CloudTrail, so the account needs a trail. enabled = false pauses it. The topic must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "settings_changed", "schema_changed", "keys_changed"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, item in var.alerts : try(can(regex("^[a-z][a-z0-9_-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-graphql-${label}") <= 64 && item != null, false)])
    error_message = "alerts labels start with a lowercase letter and have only lowercase letters, digits, _ and -, <application>-<environment>-<name>-graphql-<label> is at most 64 characters, and entries must not be null. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(can(regex("^[a-z][a-z0-9_-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-graphql-${label}") <= 64 && item != null, false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.alerts : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn)), false)])}."
  }

  validation {
    condition     = alltrue([for label, item in var.alerts : try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "schema_changed", "resolvers_changed", "keys_changed"])) == 0, false)])
    error_message = "alerts[*].events takes deleted, settings_changed, schema_changed, resolvers_changed and keys_changed, at least one. Wrong: ${join(", ", [for label, item in var.alerts : label if !try(length(item.events) > 0 && length(setsubtract(item.events, ["deleted", "settings_changed", "schema_changed", "resolvers_changed", "keys_changed"])) == 0, false)])}."
  }
}
