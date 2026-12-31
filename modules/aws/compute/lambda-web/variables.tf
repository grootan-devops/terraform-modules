variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new function with new addresses."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter or digit and have only letters, digits, _ and -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes a new function with new addresses."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^([A-Za-z0-9_-]*[A-Za-z0-9])$", var.name))
    error_message = "name must have only letters, digits, _ and -, and end with a letter or digit. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "<application>-<environment>-<name> must be at most 64 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "encryption" {
  description = "Encryption of the code, the environment variables and the logs: customer_key uses kms_key_arn, aws_key uses keys of AWS. AWS never stores them unencrypted. A change makes new revisions."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. Its policy must allow Lambda, see the README. An endpoint in more than one Region needs a multi-Region key with a copy in each of them. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption customer_key, and leave it out with aws_key."
  }
}

variable "revisions" {
  description = "Releases of your app, by your own label. code is a .zip in a bucket with versioning; its bucket policy must allow Lambda, see the README. runtime is nodejs24.x, nodejs26.x or python3.15 (preview). Each change makes a new revision, moves the traffic to it and then deletes the old one. Keep two labels for a slow rollout, see endpoints. environment_variables are not for secrets. requests_per_environment is how many requests one environment takes at the same time."
  type = map(object({
    code = object({
      bucket     = string
      key        = string
      version_id = optional(string, null)
    })
    runtime                  = optional(string, "nodejs24.x")
    description              = optional(string, null)
    environment_variables    = optional(map(string), {})
    timeout_seconds          = optional(number, 30)
    requests_per_environment = optional(number, 64)
  }))
  nullable = false

  validation {
    condition     = length(var.revisions) > 0 && alltrue([for label in keys(var.revisions) : can(regex("^[a-z0-9][a-z0-9_-]{0,39}$", label))])
    error_message = "revisions needs at least one entry, and labels must have only lowercase letters, digits, _ and -, up to 40. Got: ${join(", ", keys(var.revisions))}."
  }

  validation {
    condition     = alltrue([for revision in values(var.revisions) : can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", revision.code.bucket)) && length(revision.code.key) >= 1 && length(revision.code.key) <= 1024 && try(revision.code.version_id == null ? true : length(revision.code.version_id) > 0, false)])
    error_message = "revisions[*].code needs the name of a bucket, not its ARN, and the key of a .zip. version_id must be null or an object version."
  }

  validation {
    condition     = length([for label, revision in var.revisions : label if !contains(["nodejs24.x", "nodejs26.x", "python3.15"], revision.runtime)]) == 0
    error_message = "revisions[*].runtime must be nodejs24.x, nodejs26.x or python3.15. Wrong: ${join(", ", [for label, revision in var.revisions : label if !contains(["nodejs24.x", "nodejs26.x", "python3.15"], revision.runtime)])}."
  }

  validation {
    condition     = length([for label, revision in var.revisions : label if revision.timeout_seconds < 3 || revision.timeout_seconds > 900 || floor(revision.timeout_seconds) != revision.timeout_seconds || revision.requests_per_environment < 1 || revision.requests_per_environment > 128 || floor(revision.requests_per_environment) != revision.requests_per_environment]) == 0
    error_message = "revisions[*].timeout_seconds must be a whole number from 3 to 900, and requests_per_environment from 1 to 128. Wrong: ${join(", ", [for label, revision in var.revisions : label if revision.timeout_seconds < 3 || revision.timeout_seconds > 900 || floor(revision.timeout_seconds) != revision.timeout_seconds || revision.requests_per_environment < 1 || revision.requests_per_environment > 128 || floor(revision.requests_per_environment) != revision.requests_per_environment])}."
  }

  validation {
    condition     = length([for label, revision in var.revisions : label if !try(revision.description == null ? true : length(revision.description) >= 1 && length(revision.description) <= 256, false)]) == 0
    error_message = "revisions[*].description must be null or 1 to 256 characters. Wrong: ${join(", ", [for label, revision in var.revisions : label if !try(revision.description == null ? true : length(revision.description) >= 1 && length(revision.description) <= 256, false)])}."
  }

  validation {
    condition     = length(setintersection(flatten([for revision in values(var.revisions) : keys(revision.environment_variables)]), ["AWS_ACCESS_KEY", "AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SECRET_KEY", "AWS_SECURITY_TOKEN", "AWS_SESSION_TOKEN", "AWS_DEFAULT_REGION", "AWS_REGION", "AWS_LAMBDA_HTTP_ENDPOINT", "AWS_LAMBDA_RUNTIME_API", "AWS_LAMBDA_INITIALIZATION_TYPE", "AWS_LAMBDA_FUNCTION_MEMORY_SIZE", "AWS_LAMBDA_METADATA_API", "AWS_LAMBDA_METADATA_TOKEN"])) == 0
    error_message = "revisions[*].environment_variables must not have names that Lambda sets itself, such as AWS_REGION and AWS_LAMBDA_HTTP_ENDPOINT."
  }

  validation {
    condition     = length([for label, revision in var.revisions : label if sum(concat([0], [for key, value in revision.environment_variables : length(key) + length(value)])) > 32768]) == 0
    error_message = "revisions[*].environment_variables must be at most 32 KB together."
  }
}

variable "endpoints" {
  description = "Addresses of the app, by your own label, up to 10. By default there is one, live, and callers must sign their requests with IAM. public = true lets everybody on the internet in without a login. weights is the share of each revision in percent, two at most; it can stay empty with one revision. type HomeRegion serves from this Region, MultiRegion from several with one address, PerRegion from several with one address each; the last two need regions. max_environments and requests_per_second limit the load and the cost in each Region; 0 requests blocks all traffic."
  type = map(object({
    public              = optional(bool, false)
    weights             = optional(map(number), {})
    type                = optional(string, "HomeRegion")
    regions             = optional(set(string), [])
    max_environments    = optional(number, null)
    requests_per_second = optional(number, null)
    description         = optional(string, null)
  }))
  default  = { live = {} }
  nullable = false

  validation {
    condition     = length(var.endpoints) <= 10 && alltrue([for label in keys(var.endpoints) : can(regex("^[a-z0-9]([a-z0-9_-]{0,38}[a-z0-9])?$", label))])
    error_message = "endpoints takes up to 10 entries, and labels must have only lowercase letters, digits, _ and -, not at the start or end, up to 40. Got: ${join(", ", keys(var.endpoints))}."
  }

  validation {
    condition     = length([for label, endpoint in var.endpoints : label if length(endpoint.weights) == 0 ? length(var.revisions) != 1 : length(setsubtract(keys(endpoint.weights), keys(var.revisions))) > 0 || length(endpoint.weights) > 2 || sum(values(endpoint.weights)) != 100 || !alltrue([for weight in values(endpoint.weights) : weight >= 1 && floor(weight) == weight])]) == 0
    error_message = "endpoints[*].weights must name one or two labels of revisions with whole numbers that add up to 100. It can stay empty only with one revision. Wrong: ${join(", ", [for label, endpoint in var.endpoints : label if length(endpoint.weights) == 0 ? length(var.revisions) != 1 : length(setsubtract(keys(endpoint.weights), keys(var.revisions))) > 0 || length(endpoint.weights) > 2 || sum(values(endpoint.weights)) != 100 || !alltrue([for weight in values(endpoint.weights) : weight >= 1 && floor(weight) == weight])])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : contains(["HomeRegion", "MultiRegion", "PerRegion"], endpoint.type)])
    error_message = "endpoints[*].type must be HomeRegion, MultiRegion or PerRegion. Got: ${join(", ", [for endpoint in values(var.endpoints) : endpoint.type])}."
  }

  validation {
    condition     = length([for label, endpoint in var.endpoints : label if(endpoint.type == "HomeRegion") != (length(endpoint.regions) == 0) || !alltrue([for region in endpoint.regions : can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", region))])]) == 0
    error_message = "endpoints[*].regions needs at least one other Region with type MultiRegion and PerRegion, and must be empty with HomeRegion. Wrong: ${join(", ", [for label, endpoint in var.endpoints : label if(endpoint.type == "HomeRegion") != (length(endpoint.regions) == 0) || !alltrue([for region in endpoint.regions : can(regex("^[a-z]{2,4}(-[a-z]+)+-[0-9]$", region))])])}."
  }

  validation {
    condition     = var.network == null || alltrue([for endpoint in values(var.endpoints) : endpoint.type == "HomeRegion"])
    error_message = "endpoints[*].type must be HomeRegion with network: AWS lets a function in more than one Region not into a VPC."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : endpoint.type == "HomeRegion"]) || var.kms_key_arn == null ? true : strcontains(var.kms_key_arn, ":key/mrk-")
    error_message = "endpoints in more than one Region need a multi-Region key, key/mrk-..., with a copy in each Region, or encryption aws_key."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(endpoint.max_environments == null ? true : endpoint.max_environments >= 2 && endpoint.max_environments <= 10000 && floor(endpoint.max_environments) == endpoint.max_environments, false)])
    error_message = "endpoints[*].max_environments must be null or a whole number from 2 to 10000."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(endpoint.requests_per_second == null ? true : contains(concat(range(0, 1001, 100), range(2000, 10001, 1000)), endpoint.requests_per_second), false)])
    error_message = "endpoints[*].requests_per_second must be null, 0, 100 to 1000 in steps of 100, or 2000 to 10000 in steps of 1000."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(endpoint.description == null ? true : length(endpoint.description) >= 1 && length(endpoint.description) <= 256, false)])
    error_message = "endpoints[*].description must be null or 1 to 256 characters."
  }
}

variable "callers" {
  description = "Who may call the endpoints that are not public, by your own label. Each entry has exactly one of role_arns (IAM roles or users, also of other accounts), account_ids, organization_id and cloudfront_distribution_arns. endpoints limits it to some labels, empty means all. Roles of this account can use invoke_policy_json in place of an entry; roles of another account need both."
  type = map(object({
    role_arns                    = optional(list(string), [])
    account_ids                  = optional(list(string), [])
    organization_id              = optional(string, null)
    cloudfront_distribution_arns = optional(list(string), [])
    endpoints                    = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label in keys(var.callers) : can(regex("^[a-z0-9][a-z0-9_-]{0,39}$", label))])
    error_message = "callers labels must have only lowercase letters, digits, _ and -, up to 40. Got: ${join(", ", keys(var.callers))}."
  }

  validation {
    condition     = length([for label, caller in var.callers : label if(length(caller.role_arns) > 0 ? 1 : 0) + (length(caller.account_ids) > 0 ? 1 : 0) + (caller.organization_id != null ? 1 : 0) + (length(caller.cloudfront_distribution_arns) > 0 ? 1 : 0) != 1]) == 0
    error_message = "callers entries need exactly one of role_arns, account_ids, organization_id and cloudfront_distribution_arns. Wrong: ${join(", ", [for label, caller in var.callers : label if(length(caller.role_arns) > 0 ? 1 : 0) + (length(caller.account_ids) > 0 ? 1 : 0) + (caller.organization_id != null ? 1 : 0) + (length(caller.cloudfront_distribution_arns) > 0 ? 1 : 0) != 1])}."
  }

  validation {
    condition     = alltrue(flatten([for caller in values(var.callers) : [for arn in caller.role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/[A-Za-z0-9+=,.@_/-]+$", arn))]]))
    error_message = "callers[*].role_arns must be ARNs of IAM roles or users, without wildcards."
  }

  validation {
    condition     = alltrue(flatten([for caller in values(var.callers) : [for id in caller.account_ids : can(regex("^[0-9]{12}$", id))]]))
    error_message = "callers[*].account_ids must be account IDs with 12 digits."
  }

  validation {
    condition     = alltrue([for caller in values(var.callers) : try(caller.organization_id == null ? true : can(regex("^o-[a-z0-9]{10,32}$", caller.organization_id)), false)])
    error_message = "callers[*].organization_id must be the ID of an organization, o-..."
  }

  validation {
    condition     = alltrue(flatten([for caller in values(var.callers) : [for arn in caller.cloudfront_distribution_arns : can(regex("^arn:aws[a-z-]*:cloudfront::[0-9]{12}:distribution/[A-Z0-9]+$", arn))]]))
    error_message = "callers[*].cloudfront_distribution_arns must be ARNs of CloudFront distributions."
  }

  validation {
    condition     = length(setsubtract(flatten([for caller in values(var.callers) : tolist(caller.endpoints)]), [for label, endpoint in var.endpoints : label if !endpoint.public])) == 0
    error_message = "callers[*].endpoints must name endpoints that exist and are not public: AWS does not check callers of a public one. Wrong: ${join(", ", setsubtract(flatten([for caller in values(var.callers) : tolist(caller.endpoints)]), [for label, endpoint in var.endpoints : label if !endpoint.public]))}."
  }
}

variable "network" {
  description = "Way into your VPC, off by default. The module makes a network connector in subnet_ids (at least two zones) with security_group_ids, or uses the one in connector, with the ARN of a version, ...:network-connector:<id>:<version>. All outgoing traffic then goes through the VPC, so it needs a NAT gateway for the internet. ipv6 also gives IPv6 addresses. operator_policy_arns are more policies for the role of the connector. It does not make the address of the app private."
  type = object({
    subnet_ids           = optional(list(string), [])
    security_group_ids   = optional(list(string), [])
    ipv6                 = optional(bool, false)
    operator_policy_arns = optional(list(string), [])
    connector            = optional(object({ version_arn = string }), null)
  })
  default = null

  validation {
    condition     = var.network == null ? true : var.network.connector != null ? length(var.network.subnet_ids) + length(var.network.security_group_ids) + length(var.network.operator_policy_arns) == 0 && !var.network.ipv6 : length(var.network.subnet_ids) >= 2 && length(var.network.security_group_ids) >= 1
    error_message = "network needs at least two subnet_ids and one of security_group_ids, or only connector."
  }

  validation {
    condition     = var.network == null ? true : alltrue(concat([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))], [for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]))
    error_message = "network.subnet_ids must be subnet IDs, subnet-..., and security_group_ids security group IDs, sg-..."
  }

  validation {
    condition     = try(var.network.connector, null) == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:network-connector:[A-Za-z0-9_-]+:[0-9]+$", var.network.connector.version_arn))
    error_message = "network.connector.version_arn must be the ARN of a connector with its version at the end, such as ...:network-connector:nc-0a1b2c3d:4."
  }

  validation {
    condition     = var.network == null ? true : alltrue([for arn in var.network.operator_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "network.operator_policy_arns must be ARNs of IAM policies."
  }
}

variable "execution_role" {
  description = "Rights of your code. The module makes a role that can only write its own logs, when logs.create is true. managed_policy_arns and inline_policies (name to JSON) add rights. arn uses a role of yours in its place, which Lambda must be allowed to assume."
  type = object({
    arn                 = optional(string, null)
    managed_policy_arns = optional(list(string), [])
    inline_policies     = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.execution_role == null ? true : (var.execution_role.arn == null) == (length(var.execution_role.managed_policy_arns) + length(var.execution_role.inline_policies) > 0) && (var.execution_role.arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.execution_role.arn)))
    error_message = "execution_role needs either arn, the ARN of an IAM role, or managed_policy_arns and inline_policies for the role of the module: it changes no role that it did not make."
  }

  validation {
    condition     = alltrue([for arn in var.execution_role == null ? [] : var.execution_role.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "execution_role.managed_policy_arns must be ARNs of IAM policies."
  }

  validation {
    condition     = alltrue([for name, policy in var.execution_role == null ? {} : var.execution_role.inline_policies : name != "write-logs" && can(jsondecode(policy).Statement)])
    error_message = "execution_role.inline_policies must be JSON policies with a Statement, and the name write-logs belongs to the module."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the roles that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "logs" {
  description = "Logs of the app and of Lambda, off by default. The module makes the log groups that Lambda uses in every Region of the endpoints, with the encryption of the module, and keeps them for retention_in_days. application_level is TRACE, DEBUG, INFO, WARN, ERROR or FATAL, system_level is DEBUG, INFO or WARN. A change of a level makes new revisions."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3)
    application_level = optional(string, "INFO")
    system_level      = optional(string, "INFO")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.logs.retention_in_days}."
  }

  validation {
    condition     = contains(["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"], var.logs.application_level) && contains(["DEBUG", "INFO", "WARN"], var.logs.system_level)
    error_message = "logs.application_level must be TRACE, DEBUG, INFO, WARN, ERROR or FATAL, and system_level DEBUG, INFO or WARN. Got ${var.logs.application_level} and ${var.logs.system_level}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys for each endpoint: <label>_errors, <label>_rate_limited, <label>_environments_limited, <label>_account_rate_limited, <label>_account_vcpu_limited, <label>_environments (80 percent of max_environments, when it is set), and only with a threshold <label>_client_errors and <label>_requests. memory is for the whole function. disabled skips single keys, thresholds changes them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}
