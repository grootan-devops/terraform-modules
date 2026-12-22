variable "application" {
  description = "Application label: first part of the rendered name <application>-<environment>-<name> and the Application tag. Non-empty; letters, digits and _ + = . @ - only (the IAM role name character set, because role names are built from it)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.application))
    error_message = "application ${jsonencode(var.application)} must be non-empty and use only letters, digits and _ + = . @ -."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment ${jsonencode(var.environment)} is not allowed. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name: last part of the rendered name <application>-<environment>-<name>, which names the GraphQL API and prefixes the roles, log group tag and alarms. Non-empty; letters, digits and _ + = . @ - only. The rendered name is at most 180 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_+=.@-]+$", var.name))
    error_message = "name ${jsonencode(var.name)} must be non-empty and use only letters, digits and _ + = . @ -."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 180
    error_message = "The rendered name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters; the limit is 180, so role names (<rendered>-ds-<data source key>) stay within the 256-character Name tag limit before IAM truncation."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. Together with the 4 governance tags at most 46 distinct keys (AWS allows 50; the rest is headroom for provider default_tags). Keys 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -; no aws: prefix; unique ignoring case; no case variant of Application, Environment, Name or ManagedBy. Governance tags are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"])) <= 46
    error_message = "tags plus the 4 governance tags give ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy"]))} distinct keys; the limit is 46."
  }

  validation {
    condition = alltrue([
      for key, value in var.tags :
      can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) && can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))
    ])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 characters of letters, digits, spaces and _ . : / = + @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{1,128}$", key)) || !can(regex("^[\\p{L}\\p{Z}\\p{N}_.:/=+@-]{0,256}$", value))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case. Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }

  validation {
    condition = length(distinct([for key in keys(var.tags) : lower(key)])) == length(var.tags) && alltrue([
      for key in keys(var.tags) :
      !contains(["application", "environment", "name", "managedby"], lower(key)) || contains(["Application", "Environment", "Name", "ManagedBy"], key)
    ])
    error_message = "tags keys must be unique ignoring case (IAM tag keys are case-insensitive) and must not be a case variant of Application, Environment, Name or ManagedBy. Got: ${join(", ", keys(var.tags))}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts the AppSync log group. Required. CloudWatch Logs accepts only the key ARN, so key IDs and aliases are rejected. Create the key with security/kms at the root of your stack (same account and Region) and pass its arn. The AppSync cache cannot use a customer managed key (see README)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn))
    error_message = "kms_key_arn ${jsonencode(var.kms_key_arn)} must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<id>). Key IDs, aliases and AWS managed keys are not accepted."
  }
}

variable "schema" {
  description = "GraphQL schema in SDL. Set exactly one of definition (the SDL text) or file (a path to an SDL file, for example \"$${path.module}/schema.graphql\"). Must not be empty; at most 1,048,576 characters (the AppSync 1 MB schema document quota)."
  type = object({
    definition = optional(string)
    file       = optional(string)
  })
  nullable = false

  validation {
    condition     = (var.schema.definition == null) != (var.schema.file == null)
    error_message = "schema must set exactly one of definition or file. Got definition ${var.schema.definition == null ? "unset" : "set"} and file ${var.schema.file == null ? "unset" : "set"}."
  }

  validation {
    condition     = var.schema.definition != null ? trimspace(var.schema.definition) != "" : try(trimspace(file(var.schema.file)) != "", false)
    error_message = "schema must not be empty: definition must hold SDL text, or file must name a readable, non-empty SDL file. Got file ${jsonencode(var.schema.file)}."
  }

  validation {
    condition     = var.schema.definition != null ? length(var.schema.definition) <= 1048576 : try(length(file(var.schema.file)) <= 1048576, true)
    error_message = "schema is larger than 1,048,576 characters, the AppSync schema document quota (1 MB, not adjustable)."
  }
}

variable "authentication" {
  description = "Authentication providers. The first entry is the default mode; the rest are additional modes (at most 50 in total). type is API_KEY, AWS_IAM, AMAZON_COGNITO_USER_POOLS, OPENID_CONNECT or AWS_LAMBDA. Set cognito, oidc or lambda only for the matching type. API_KEY, AWS_IAM and AWS_LAMBDA may each appear once. The module never creates API keys (see README)."
  type = list(object({
    type = string
    cognito = optional(object({
      user_pool_id        = string
      app_id_client_regex = optional(string)
      default_action      = optional(string)
    }))
    oidc = optional(object({
      issuer    = string
      client_id = optional(string)
      auth_ttl  = optional(number)
      iat_ttl   = optional(number)
    }))
    lambda = optional(object({
      function_arn                   = string
      result_ttl_in_seconds          = optional(number, 300)
      identity_validation_expression = optional(string)
    }))
  }))
  default  = [{ type = "AWS_IAM" }]
  nullable = false

  validation {
    condition     = length(var.authentication) >= 1 && length(var.authentication) <= 50
    error_message = "authentication must hold 1 to 50 providers (the first is the default mode; AppSync allows 50 per API). Got ${length(var.authentication)}."
  }

  validation {
    condition     = alltrue([for provider in var.authentication : contains(["API_KEY", "AWS_IAM", "AMAZON_COGNITO_USER_POOLS", "OPENID_CONNECT", "AWS_LAMBDA"], provider.type)])
    error_message = "authentication type must be one of API_KEY, AWS_IAM, AMAZON_COGNITO_USER_POOLS, OPENID_CONNECT, AWS_LAMBDA. Got: ${join(", ", [for provider in var.authentication : provider.type])}."
  }

  validation {
    condition = alltrue([
      for provider in var.authentication :
      (provider.cognito != null) == (provider.type == "AMAZON_COGNITO_USER_POOLS") &&
      (provider.oidc != null) == (provider.type == "OPENID_CONNECT") &&
      (provider.lambda != null) == (provider.type == "AWS_LAMBDA")
    ])
    error_message = "Each authentication entry sets exactly the block for its type: cognito for AMAZON_COGNITO_USER_POOLS, oidc for OPENID_CONNECT, lambda for AWS_LAMBDA, none for API_KEY and AWS_IAM. Types given: ${join(", ", [for provider in var.authentication : provider.type])}."
  }

  validation {
    condition = alltrue(concat(
      [for type in ["API_KEY", "AWS_IAM", "AWS_LAMBDA"] : length([for provider in var.authentication : provider if provider.type == type]) <= 1],
      [length(distinct([for provider in var.authentication : provider.cognito.user_pool_id if provider.cognito != null])) == length([for provider in var.authentication : provider if provider.cognito != null])],
      [length(distinct([for provider in var.authentication : provider.oidc.issuer if provider.oidc != null])) == length([for provider in var.authentication : provider if provider.oidc != null])],
    ))
    error_message = "authentication may hold API_KEY, AWS_IAM and AWS_LAMBDA at most once each, and no Cognito user pool or OIDC issuer twice. Types given: ${join(", ", [for provider in var.authentication : provider.type])}."
  }

  validation {
    condition     = alltrue([for provider in var.authentication : provider.cognito == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+_[0-9A-Za-z]+$", provider.cognito.user_pool_id))])
    error_message = "authentication cognito.user_pool_id must look like <region>_<id>, for example us-east-1_AbCdEf123. Got: ${join(", ", compact([for provider in var.authentication : try(provider.cognito.user_pool_id, null)]))}."
  }

  validation {
    condition = alltrue([
      for index, provider in var.authentication :
      provider.cognito == null || (index == 0 ? contains(["ALLOW", "DENY"], coalesce(provider.cognito.default_action, "ALLOW")) : provider.cognito.default_action == null)
    ])
    error_message = "authentication cognito.default_action is ALLOW or DENY (default ALLOW) and may be set only on the first (default) provider; AppSync has no default action for additional Cognito providers."
  }

  validation {
    condition = alltrue([
      for provider in var.authentication :
      provider.lambda == null || (
        can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", provider.lambda.function_arn)) &&
        provider.lambda.result_ttl_in_seconds >= 0 && provider.lambda.result_ttl_in_seconds <= 3600
      )
    ])
    error_message = "authentication lambda.function_arn must be a Lambda function ARN and lambda.result_ttl_in_seconds 0 to 3600. Got: ${join(", ", [for provider in var.authentication : "${provider.lambda.function_arn} (ttl ${provider.lambda.result_ttl_in_seconds})" if provider.lambda != null])}."
  }

  validation {
    condition = alltrue([
      for provider in var.authentication :
      provider.oidc == null || (
        can(regex("^https://\\S+$", provider.oidc.issuer)) &&
        coalesce(provider.oidc.auth_ttl, 0) >= 0 && coalesce(provider.oidc.iat_ttl, 0) >= 0
      )
    ])
    error_message = "authentication oidc.issuer must be an https:// URL and oidc.auth_ttl and oidc.iat_ttl (milliseconds) must be 0 or more. Got issuers: ${join(", ", compact([for provider in var.authentication : try(provider.oidc.issuer, null)]))}."
  }
}

variable "api" {
  description = "GraphQL API settings. visibility PRIVATE (default; reachable only through an appsync-api interface VPC endpoint) or GLOBAL (public endpoint, explicit opt-in); it cannot change after creation, so a change replaces the API. introspection_enabled (default false). query_depth_limit 0 (no limit) or 1 to 75. resolver_count_limit 0 (AWS default 10,000) or 1 to 10,000. xray_enabled (default true)."
  type = object({
    visibility            = optional(string, "PRIVATE")
    introspection_enabled = optional(bool, false)
    query_depth_limit     = optional(number, 0)
    resolver_count_limit  = optional(number, 0)
    xray_enabled          = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["PRIVATE", "GLOBAL"], var.api.visibility)
    error_message = "api.visibility ${jsonencode(var.api.visibility)} is not allowed. Allowed values: PRIVATE, GLOBAL."
  }

  validation {
    condition     = var.api.query_depth_limit >= 0 && var.api.query_depth_limit <= 75 && floor(var.api.query_depth_limit) == var.api.query_depth_limit && var.api.resolver_count_limit >= 0 && var.api.resolver_count_limit <= 10000 && floor(var.api.resolver_count_limit) == var.api.resolver_count_limit
    error_message = "api.query_depth_limit must be a whole number 0 to 75 and api.resolver_count_limit 0 to 10000. Got ${var.api.query_depth_limit} and ${var.api.resolver_count_limit}."
  }
}

variable "logging" {
  description = "Logging. AppSync always logs requests to the module's log group /aws/appsync/apis/<api id>, encrypted with kms_key_arn. field_log_level NONE, ERROR (default), INFO, DEBUG or ALL. exclude_verbose_content (default true) drops headers, context and evaluated templates, which can carry tokens. retention_in_days (default 30) is a CloudWatch Logs retention value."
  type = object({
    field_log_level         = optional(string, "ERROR")
    exclude_verbose_content = optional(bool, true)
    retention_in_days       = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["NONE", "ERROR", "INFO", "DEBUG", "ALL"], var.logging.field_log_level)
    error_message = "logging.field_log_level ${jsonencode(var.logging.field_log_level)} is not allowed. Allowed values: NONE, ERROR, INFO, DEBUG, ALL."
  }

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days ${var.logging.retention_in_days} is not allowed. Allowed values: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of every role this module creates (the logging role and each data source role). null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|aws):policy/[A-Za-z0-9+=,.@_/-]+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn ${jsonencode(var.permissions_boundary_arn)} must be an IAM policy ARN (arn:<partition>:iam::<account or aws>:policy/<name>) or null."
  }
}

variable "data_sources" {
  description = "Data sources keyed by data source name ([_A-Za-z][_0-9A-Za-z]*, at most 64 characters). type is AWS_LAMBDA, AMAZON_DYNAMODB, AMAZON_OPENSEARCH_SERVICE, HTTP, RELATIONAL_DATABASE, AMAZON_EVENTBRIDGE or NONE; set only the block for that type (none for NONE). The module creates one least-privilege role per data source that needs one, from the ARNs given (see README)."
  type = map(object({
    type        = string
    description = optional(string)
    lambda = optional(object({
      function_arn = string
    }))
    dynamodb = optional(object({
      table_arn              = string
      index_names            = optional(set(string), [])
      read_only              = optional(bool, false)
      use_caller_credentials = optional(bool, false)
      versioned              = optional(bool, false)
      delta_sync = optional(object({
        table_arn            = string
        base_table_ttl       = optional(number)
        delta_sync_table_ttl = optional(number)
      }))
    }))
    opensearch = optional(object({
      domain_arn = string
      endpoint   = string
    }))
    http = optional(object({
      endpoint = string
      iam_signing = optional(object({
        signing_region       = string
        signing_service_name = string
        actions              = set(string)
        resource_arns        = set(string)
      }))
    }))
    rds = optional(object({
      cluster_arn        = string
      secret_arn         = string
      secret_kms_key_arn = optional(string)
      database_name      = optional(string)
      schema             = optional(string)
    }))
    eventbridge = optional(object({
      event_bus_arn = string
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.data_sources) : can(regex("^[_A-Za-z][_0-9A-Za-z]{0,63}$", key))])
    error_message = "data_sources keys are data source names: [_A-Za-z][_0-9A-Za-z]*, 1 to 64 characters. Invalid: ${join(", ", [for key in keys(var.data_sources) : key if !can(regex("^[_A-Za-z][_0-9A-Za-z]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : contains(["AWS_LAMBDA", "AMAZON_DYNAMODB", "AMAZON_OPENSEARCH_SERVICE", "HTTP", "RELATIONAL_DATABASE", "AMAZON_EVENTBRIDGE", "NONE"], source.type)])
    error_message = "data_sources type must be one of AWS_LAMBDA, AMAZON_DYNAMODB, AMAZON_OPENSEARCH_SERVICE, HTTP, RELATIONAL_DATABASE, AMAZON_EVENTBRIDGE, NONE. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.type}"])}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) :
      (source.lambda != null) == (source.type == "AWS_LAMBDA") &&
      (source.dynamodb != null) == (source.type == "AMAZON_DYNAMODB") &&
      (source.opensearch != null) == (source.type == "AMAZON_OPENSEARCH_SERVICE") &&
      (source.http != null) == (source.type == "HTTP") &&
      (source.rds != null) == (source.type == "RELATIONAL_DATABASE") &&
      (source.eventbridge != null) == (source.type == "AMAZON_EVENTBRIDGE")
    ])
    error_message = "Each data source sets exactly the block for its type: lambda (AWS_LAMBDA), dynamodb (AMAZON_DYNAMODB), opensearch (AMAZON_OPENSEARCH_SERVICE), http (HTTP), rds (RELATIONAL_DATABASE), eventbridge (AMAZON_EVENTBRIDGE), none for NONE. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.type}"])}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : source.lambda == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_$-]{1,128})?$", source.lambda.function_arn))])
    error_message = "data_sources lambda.function_arn must be a Lambda function ARN, optionally qualified. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.lambda.function_arn}" if source.lambda != null])}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) :
      source.dynamodb == null || (
        can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", source.dynamodb.table_arn)) &&
        alltrue([for index in source.dynamodb.index_names : can(regex("^[A-Za-z0-9_.-]{3,255}$", index))]) &&
        (source.dynamodb.delta_sync == null || can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", try(source.dynamodb.delta_sync.table_arn, ""))))
      )
    ])
    error_message = "data_sources dynamodb.table_arn and dynamodb.delta_sync.table_arn must be DynamoDB table ARNs (arn:<partition>:dynamodb:<region>:<account>:table/<name>) and index_names 3 to 255 characters of letters, digits and _ . -. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.dynamodb.table_arn}" if source.dynamodb != null])}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) :
      source.opensearch == null || (
        can(regex("^arn:aws[a-z-]*:es:[a-z0-9-]+:[0-9]{12}:domain/[a-z][a-z0-9-]{2,27}$", source.opensearch.domain_arn)) &&
        can(regex("^https://\\S+$", source.opensearch.endpoint))
      )
    ])
    error_message = "data_sources opensearch.domain_arn must be an OpenSearch domain ARN (arn:<partition>:es:<region>:<account>:domain/<name>) and opensearch.endpoint an https:// URL. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.opensearch.domain_arn} ${source.opensearch.endpoint}" if source.opensearch != null])}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) :
      source.http == null || (
        can(regex("^https://\\S+$", source.http.endpoint)) &&
        (try(source.http.iam_signing, null) == null || (
          length(source.http.iam_signing.actions) > 0 && length(source.http.iam_signing.resource_arns) > 0 &&
          alltrue([for action in source.http.iam_signing.actions : can(regex("^[a-z0-9-]+:[A-Za-z0-9]+$", action))]) &&
          alltrue([for arn in source.http.iam_signing.resource_arns : can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[^*]+$", arn))]) &&
          can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]+$", source.http.iam_signing.signing_region)) &&
          can(regex("^[a-z0-9-]+$", source.http.iam_signing.signing_service_name))
        ))
      )
    ])
    error_message = "data_sources http.endpoint must be an https:// URL (AppSync security best practice). With http.iam_signing: actions are exact service:Action names and resource_arns are ARNs, both non-empty and without *; signing_region is a Region code and signing_service_name a service name such as states. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.http.endpoint}" if source.http != null])}."
  }

  validation {
    condition = alltrue([
      for source in values(var.data_sources) :
      source.rds == null || (
        can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster:[a-z][a-z0-9-]{0,62}$", source.rds.cluster_arn)) &&
        can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", source.rds.secret_arn)) &&
        (try(source.rds.secret_kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", source.rds.secret_kms_key_arn)))
      )
    ])
    error_message = "data_sources rds.cluster_arn must be an Aurora cluster ARN (arn:<partition>:rds:<region>:<account>:cluster:<id>), rds.secret_arn a Secrets Manager secret ARN and rds.secret_kms_key_arn null or a KMS key ARN. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.rds.cluster_arn}" if source.rds != null])}."
  }

  validation {
    condition     = alltrue([for source in values(var.data_sources) : source.eventbridge == null || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/[A-Za-z0-9._/-]{1,256}$", source.eventbridge.event_bus_arn))])
    error_message = "data_sources eventbridge.event_bus_arn must be an EventBridge event bus ARN. Got: ${join(", ", [for key, source in var.data_sources : "${key}=${source.eventbridge.event_bus_arn}" if source.eventbridge != null])}."
  }
}

variable "functions" {
  description = "Pipeline functions keyed by function name ([_A-Za-z][_0-9A-Za-z]*, at most 64 characters). data_source names a data_sources key. Use code (APPSYNC_JS 1.0.0, at most 32,768 characters) or VTL request_template and response_template (2018-05-29, at most 65,536 characters each), not both; VTL templates are required unless the data source is AWS_LAMBDA. max_batch_size 0 to 2000."
  type = map(object({
    data_source       = string
    description       = optional(string)
    code              = optional(string)
    request_template  = optional(string)
    response_template = optional(string)
    max_batch_size    = optional(number)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.functions) : can(regex("^[_A-Za-z][_0-9A-Za-z]{0,63}$", key))])
    error_message = "functions keys are function names: [_A-Za-z][_0-9A-Za-z]*, 1 to 64 characters. Invalid: ${join(", ", [for key in keys(var.functions) : key if !can(regex("^[_A-Za-z][_0-9A-Za-z]{0,63}$", key))])}."
  }

  validation {
    condition     = alltrue([for function in values(var.functions) : contains(keys(var.data_sources), function.data_source)])
    error_message = "functions data_source must name a data_sources key. Unknown: ${join(", ", [for key, function in var.functions : "${key}=${function.data_source}" if !contains(keys(var.data_sources), function.data_source)])}. Known: ${join(", ", keys(var.data_sources))}."
  }

  validation {
    condition = alltrue([
      for function in values(var.functions) :
      function.code != null ? (function.request_template == null && function.response_template == null) : (
        (function.request_template != null && function.response_template != null) || try(var.data_sources[function.data_source].type, "") == "AWS_LAMBDA"
      )
    ])
    error_message = "Each function sets code or VTL templates, not both; without code it needs request_template and response_template unless its data source is AWS_LAMBDA (direct Lambda). Invalid: ${join(", ", [for key, function in var.functions : key if function.code != null ? (function.request_template != null || function.response_template != null) : !((function.request_template != null && function.response_template != null) || try(var.data_sources[function.data_source].type, "") == "AWS_LAMBDA")])}."
  }

  validation {
    condition = alltrue([
      for function in values(var.functions) :
      length(coalesce(function.code, " ")) <= 32768 && length(coalesce(function.request_template, " ")) <= 65536 && length(coalesce(function.response_template, " ")) <= 65536 &&
      (function.max_batch_size == null || (try(function.max_batch_size >= 0 && function.max_batch_size <= 2000, false)))
    ])
    error_message = "functions code is at most 32,768 characters, each template at most 65,536 characters (AppSync quotas) and max_batch_size 0 to 2000. Invalid: ${join(", ", [for key, function in var.functions : key if length(coalesce(function.code, " ")) > 32768 || length(coalesce(function.request_template, " ")) > 65536 || length(coalesce(function.response_template, " ")) > 65536 || !(function.max_batch_size == null || try(function.max_batch_size >= 0 && function.max_batch_size <= 2000, false))])}."
  }
}

variable "resolvers" {
  description = "Resolvers keyed by <Type>.<field> from the schema, for example Query.getOrder. kind UNIT (default, set data_source to a data_sources key) or PIPELINE (set functions: 1 to 10 functions keys, in order). Use code (APPSYNC_JS 1.0.0) or VTL request_template and response_template, not both; a UNIT resolver needs code or both templates unless its data source is AWS_LAMBDA. caching (ttl 1 to 3600, at most 25 keys) needs cache.create = true. max_batch_size 0 to 2000."
  type = map(object({
    kind              = optional(string, "UNIT")
    data_source       = optional(string)
    functions         = optional(list(string), [])
    code              = optional(string)
    request_template  = optional(string)
    response_template = optional(string)
    max_batch_size    = optional(number)
    caching = optional(object({
      ttl  = number
      keys = optional(set(string), [])
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.resolvers) : can(regex("^[_A-Za-z][_0-9A-Za-z]*\\.[_A-Za-z][_0-9A-Za-z]*$", key))])
    error_message = "resolvers keys must be <Type>.<field>, for example Query.getOrder. Invalid: ${join(", ", [for key in keys(var.resolvers) : key if !can(regex("^[_A-Za-z][_0-9A-Za-z]*\\.[_A-Za-z][_0-9A-Za-z]*$", key))])}."
  }

  validation {
    condition     = alltrue([for resolver in values(var.resolvers) : contains(["UNIT", "PIPELINE"], resolver.kind)])
    error_message = "resolvers kind must be UNIT or PIPELINE. Got: ${join(", ", [for key, resolver in var.resolvers : "${key}=${resolver.kind}"])}."
  }

  validation {
    condition = alltrue([
      for resolver in values(var.resolvers) :
      resolver.kind == "PIPELINE" ? (
        resolver.data_source == null && length(resolver.functions) >= 1 && length(resolver.functions) <= 10 && alltrue([for function in resolver.functions : contains(keys(var.functions), function)])
        ) : (
        resolver.data_source != null && contains(keys(var.data_sources), coalesce(resolver.data_source, " ")) && length(resolver.functions) == 0
      )
    ])
    error_message = "A UNIT resolver sets data_source to a data_sources key and no functions; a PIPELINE resolver sets no data_source and 1 to 10 functions keys (AppSync quota). Invalid: ${join(", ", [for key, resolver in var.resolvers : key if !(resolver.kind == "PIPELINE" ? (resolver.data_source == null && length(resolver.functions) >= 1 && length(resolver.functions) <= 10 && alltrue([for function in resolver.functions : contains(keys(var.functions), function)])) : (resolver.data_source != null && contains(keys(var.data_sources), coalesce(resolver.data_source, " ")) && length(resolver.functions) == 0))])}. Data sources: ${join(", ", keys(var.data_sources))}. Functions: ${join(", ", keys(var.functions))}."
  }

  validation {
    condition = alltrue([
      for resolver in values(var.resolvers) :
      resolver.code != null ? (resolver.request_template == null && resolver.response_template == null) : (
        resolver.kind == "PIPELINE" || (resolver.request_template != null && resolver.response_template != null) || try(var.data_sources[resolver.data_source].type, "") == "AWS_LAMBDA"
      )
    ])
    error_message = "Each resolver sets code or VTL templates, not both; a UNIT resolver without code needs request_template and response_template unless its data source is AWS_LAMBDA (direct Lambda). Invalid: ${join(", ", [for key, resolver in var.resolvers : key if resolver.code != null ? (resolver.request_template != null || resolver.response_template != null) : !(resolver.kind == "PIPELINE" || (resolver.request_template != null && resolver.response_template != null) || try(var.data_sources[resolver.data_source].type, "") == "AWS_LAMBDA")])}."
  }

  validation {
    condition = alltrue([
      for resolver in values(var.resolvers) :
      length(coalesce(resolver.code, " ")) <= 32768 && length(coalesce(resolver.request_template, " ")) <= 65536 && length(coalesce(resolver.response_template, " ")) <= 65536 &&
      (resolver.max_batch_size == null || try(resolver.max_batch_size >= 0 && resolver.max_batch_size <= 2000, false))
    ])
    error_message = "resolvers code is at most 32,768 characters, each template at most 65,536 characters (AppSync quotas) and max_batch_size 0 to 2000. Invalid: ${join(", ", [for key, resolver in var.resolvers : key if length(coalesce(resolver.code, " ")) > 32768 || length(coalesce(resolver.request_template, " ")) > 65536 || length(coalesce(resolver.response_template, " ")) > 65536 || !(resolver.max_batch_size == null || try(resolver.max_batch_size >= 0 && resolver.max_batch_size <= 2000, false))])}."
  }

  validation {
    condition = alltrue([
      for resolver in values(var.resolvers) :
      resolver.caching == null || (var.cache.create && try(resolver.caching.ttl >= 1 && resolver.caching.ttl <= 3600 && length(resolver.caching.keys) <= 25, false))
    ])
    error_message = "resolvers caching needs cache.create = true (cache.create is ${var.cache.create}), a ttl of 1 to 3600 seconds and at most 25 keys (AppSync quota). Invalid: ${join(", ", [for key, resolver in var.resolvers : key if resolver.caching != null])}."
  }
}

variable "cache" {
  description = "Server-side API cache, off by default. type SMALL (default), MEDIUM, LARGE, XLARGE, LARGE_2X, LARGE_4X, LARGE_8X or LARGE_12X (legacy T2_ and R4_ types are rejected). caching_behavior PER_RESOLVER_CACHING (default), FULL_REQUEST_CACHING or OPERATION_LEVEL_CACHING. ttl 1 to 3600 seconds (default 300). Encryption at rest and in transit is always on (AWS owned key; see README)."
  type = object({
    create           = optional(bool, false)
    type             = optional(string, "SMALL")
    caching_behavior = optional(string, "PER_RESOLVER_CACHING")
    ttl              = optional(number, 300)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["SMALL", "MEDIUM", "LARGE", "XLARGE", "LARGE_2X", "LARGE_4X", "LARGE_8X", "LARGE_12X"], var.cache.type)
    error_message = "cache.type ${jsonencode(var.cache.type)} is not allowed. Allowed values: SMALL, MEDIUM, LARGE, XLARGE, LARGE_2X, LARGE_4X, LARGE_8X, LARGE_12X."
  }

  validation {
    condition     = contains(["PER_RESOLVER_CACHING", "FULL_REQUEST_CACHING", "OPERATION_LEVEL_CACHING"], var.cache.caching_behavior)
    error_message = "cache.caching_behavior ${jsonencode(var.cache.caching_behavior)} is not allowed. Allowed values: PER_RESOLVER_CACHING, FULL_REQUEST_CACHING, OPERATION_LEVEL_CACHING."
  }

  validation {
    condition     = var.cache.ttl >= 1 && var.cache.ttl <= 3600
    error_message = "cache.ttl ${var.cache.ttl} is out of range. Allowed: 1 to 3600 seconds."
  }
}

variable "custom_domain" {
  description = "Optional custom domain, off by default. domain_name (at most 253 characters, a leading *. wildcard allowed) and certificate_arn (an ACM certificate in us-east-1, which AppSync requires) are required when create = true. The caller creates the DNS record (CNAME or Route 53 alias to the custom_domain output)."
  type = object({
    create          = optional(bool, false)
    domain_name     = optional(string)
    certificate_arn = optional(string)
    description     = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.custom_domain.create || (var.custom_domain.domain_name != null && var.custom_domain.certificate_arn != null)
    error_message = "custom_domain.create = true needs domain_name and certificate_arn."
  }

  validation {
    condition     = var.custom_domain.domain_name == null || (can(regex("^(\\*[A-Za-z0-9_-]*\\.)?([A-Za-z0-9_-]+\\.)+[A-Za-z0-9_-]+$", coalesce(var.custom_domain.domain_name, " "))) && length(coalesce(var.custom_domain.domain_name, " ")) <= 253)
    error_message = "custom_domain.domain_name ${jsonencode(var.custom_domain.domain_name)} must be a domain name of at most 253 characters, for example api.example.com or *.example.com."
  }

  validation {
    condition     = var.custom_domain.certificate_arn == null || can(regex("^arn:aws[a-z-]*:acm:us-east-1:[0-9]{12}:certificate/[0-9a-f-]{36}$", coalesce(var.custom_domain.certificate_arn, " ")))
    error_message = "custom_domain.certificate_arn ${jsonencode(var.custom_domain.certificate_arn)} must be an ACM certificate ARN in us-east-1 (AppSync custom domains need the certificate there)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: server_errors, client_errors, latency (see README for metrics and default thresholds)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["server_errors", "client_errors", "latency"], key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(["server_errors", "client_errors", "latency"], key)])}. Allowed keys: server_errors, client_errors, latency."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["server_errors", "client_errors", "latency"], key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(["server_errors", "client_errors", "latency"], key)])}. Allowed keys: server_errors, client_errors, latency."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null || can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", coalesce(var.alarms.sns_topic_arn, " ")))
    error_message = "alarms.sns_topic_arn ${jsonencode(var.alarms.sns_topic_arn)} must be an SNS topic ARN or null."
  }
}
