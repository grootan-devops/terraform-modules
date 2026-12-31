variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the application in place, but replaces roles, strategies and rules."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change renames the application in place, but replaces roles, strategies and rules."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the application in place, but replaces roles, strategies and rules."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The name <application>-<environment>-<name> must be at most 64 characters, the limit of AWS for an application. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags must have at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values 0 to 256 letters, digits, spaces and + = . _ : / @ -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/@-]{0,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "description" {
  description = "What the application is for."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.description, "-")) <= 1024
    error_message = "description must be at most 1024 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "encryption" {
  description = "Encryption of hosted content and of all deployments: customer_key uses kms_key_arn, aws_key uses a key that AWS owns. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change starts all deployments of Terraform again with the same content; put the old key into old_kms_key_arns."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "old_kms_key_arns" {
  description = "Keys that you used before kms_key_arn. reader_policy_json then still lets apps read what was deployed with them. Add the old key in the same change as the new one, and remove it when every profile was deployed again."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.old_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))])
    error_message = "old_kms_key_arns must be KMS key ARNs, not aliases. Got ${jsonencode(var.old_kms_key_arns)}."
  }
}

variable "environments" {
  description = "AppConfig environments by name, such as prod or mobile: groups of apps that get a deployment together. rollback_alarm_arns are up to 5 CloudWatch alarms that take a running deployment back. An alarm without data also does this."
  type = map(object({
    description         = optional(string, null)
    rollback_alarm_arns = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, environment in var.environments : environment != null && can(regex("^[A-Za-z0-9_-]{1,64}$", name)) && length(try(coalesce(environment.description, "-"), "-")) <= 1024])
    error_message = "environments must not be null. Names are 1 to 64 letters, digits, _ and -, and a description has at most 1024 characters. Got ${join(", ", keys(var.environments))}."
  }

  validation {
    condition     = alltrue([for environment in values(var.environments) : try(length(environment.rollback_alarm_arns) <= 5 && alltrue([for arn in environment.rollback_alarm_arns : can(regex("^arn:aws[a-z-]*:cloudwatch:[a-z0-9-]+:[0-9]{12}:alarm:.+$", arn))]), false)])
    error_message = "environments[*].rollback_alarm_arns takes at most 5 ARNs of CloudWatch alarms. Got ${jsonencode({ for name, environment in var.environments : name => try(environment.rollback_alarm_arns, null) })}."
  }
}

variable "profiles" {
  description = "Configurations by name. type is freeform (default) or feature_flags. Exactly one source: hosted = { content, content_type, version_label, changed_by_hand }, s3 = { bucket_arn, key }, parameter = { arn } or secret = { arn }. deploy_to is environment to { strategy, version }. json_schema and validator_function check the content. Never write a secret into content: it is in the state."
  type = map(object({
    description = optional(string, null)
    type        = optional(string, "freeform")
    hosted = optional(object({
      content         = string
      content_type    = optional(string, "application/json")
      version_label   = optional(string, null)
      changed_by_hand = optional(bool, false)
    }), null)
    s3                 = optional(object({ bucket_arn = string, key = string }), null)
    parameter          = optional(object({ arn = string }), null)
    secret             = optional(object({ arn = string }), null)
    json_schema        = optional(string, null)
    validator_function = optional(object({ arn = string }), null)
    deploy_to = optional(map(object({
      strategy = optional(string, "AppConfig.AllAtOnce")
      version  = optional(string, null)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, profile in var.profiles : profile != null && can(regex("^[A-Za-z0-9_.-]{1,128}$", name)) && try(contains(["feature_flags", "freeform"], profile.type), false) && length(try(coalesce(profile.description, "-"), "-")) <= 1024])
    error_message = "profiles must not be null. Names are 1 to 128 letters, digits, _ . and -, type is freeform or feature_flags, and a description has at most 1024 characters. Got ${jsonencode({ for name, profile in var.profiles : name => try(profile.type, null) })}."
  }

  validation {
    condition     = alltrue([for profile in values(var.profiles) : try(length([for source in [profile.hosted != null, profile.s3 != null, profile.parameter != null, profile.secret != null] : source if source]) == 1, false)])
    error_message = "profiles need exactly one of hosted, s3, parameter and secret. Wrong: ${join(", ", [for name, profile in var.profiles : name if !try(length([for source in [profile.hosted != null, profile.s3 != null, profile.parameter != null, profile.secret != null] : source if source]) == 1, false)])}."
  }

  validation {
    condition     = alltrue([for profile in values(var.profiles) : try(profile.hosted == null || length(profile.hosted.content) >= 1 && length(profile.hosted.content) <= 4194304 && (!strcontains(profile.hosted.content_type, "json") || can(jsondecode(profile.hosted.content))), false)])
    error_message = "profiles[*].hosted.content must have 1 to 4,194,304 characters, and be valid JSON when content_type is a JSON type. For an object use jsonencode({ ... })."
  }

  validation {
    condition     = alltrue([for profile in values(var.profiles) : try(profile.hosted == null || can(regex("^[a-z]+/[A-Za-z0-9.+-]{1,200}$", profile.hosted.content_type)) && (profile.hosted.version_label == null || can(regex("^.{0,63}[^0-9].{0,63}$", profile.hosted.version_label)) && length(profile.hosted.version_label) <= 64), false)])
    error_message = "profiles[*].hosted.content_type must be a MIME type such as application/json, application/x-yaml or text/plain, and version_label 1 to 64 characters that are not only digits."
  }

  validation {
    condition     = alltrue([for profile in values(var.profiles) : try(profile.type != "feature_flags" || profile.json_schema == null && profile.hosted.content_type == "application/json" && jsondecode(profile.hosted.content).version == "1", false)])
    error_message = "profiles with type feature_flags need hosted content of type application/json with version = \"1\", flags and values, and no json_schema: AWS checks them itself. Wrong: ${join(", ", [for name, profile in var.profiles : name if !try(profile.type != "feature_flags" || profile.json_schema == null && profile.hosted.content_type == "application/json" && jsondecode(profile.hosted.content).version == "1", false)])}."
  }

  validation {
    condition = alltrue([for profile in values(var.profiles) : try(
      (profile.s3 == null || can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", profile.s3.bucket_arn)) && can(regex("^[^/*?].{0,1000}$", profile.s3.key)) && !strcontains(profile.s3.key, "*")) &&
      (profile.parameter == null || can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:parameter/[A-Za-z0-9/_.-]+$", profile.parameter.arn))) &&
      (profile.secret == null || can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+-[A-Za-z0-9]{6}$", profile.secret.arn))), false
    )])
    error_message = "profiles need s3 = { bucket_arn, key } with the ARN of a bucket and the key of one file, parameter = { arn } with the ARN of an SSM parameter, or secret = { arn } with the full ARN of a secret, which ends with - and six characters."
  }

  validation {
    condition     = alltrue([for profile in values(var.profiles) : try((profile.json_schema == null || can(keys(jsondecode(profile.json_schema)))) && (profile.validator_function == null || can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$", profile.validator_function.arn))), false)])
    error_message = "profiles[*].json_schema must be a JSON object, such as jsonencode({ type = \"object\" }), and validator_function.arn the ARN of a Lambda function."
  }

  validation {
    condition     = alltrue(flatten([for profile in values(var.profiles) : [for environment, deployment in try(profile.deploy_to, {}) : contains(keys(var.environments), environment) && try(contains(concat(keys(var.strategies), ["AppConfig.AllAtOnce", "AppConfig.Canary10Percent20Minutes", "AppConfig.Linear20PercentEvery6Minutes", "AppConfig.Linear50PercentEvery30Seconds"]), deployment.strategy), false)]]))
    error_message = "profiles[*].deploy_to needs keys of environments (${join(", ", keys(var.environments))}), and as strategy a key of strategies, AppConfig.AllAtOnce, AppConfig.Canary10Percent20Minutes, AppConfig.Linear20PercentEvery6Minutes or AppConfig.Linear50PercentEvery30Seconds. Got ${jsonencode({ for name, profile in var.profiles : name => try(profile.deploy_to, null) })}."
  }

  validation {
    condition     = alltrue(flatten([for profile in values(var.profiles) : [for deployment in values(try(profile.deploy_to, {})) : (try(profile.hosted, null) != null) == (try(deployment.version, null) == null)]]))
    error_message = "profiles[*].deploy_to[*].version is needed exactly for s3 (version ID of the file), parameter (version number) and secret (version ID). For hosted content the module deploys its own version."
  }
}

variable "strategies" {
  description = "Own ways to roll out, by name: duration_minutes (0 to 1440), growth_percent (1 to 100) at each step, growth_type LINEAR (default) or EXPONENTIAL, and bake_minutes (0 to 1440, default 10), in which alarms can still take everything back. The strategies of AWS need no entry."
  type = map(object({
    description      = optional(string, null)
    duration_minutes = number
    growth_percent   = number
    growth_type      = optional(string, "LINEAR")
    bake_minutes     = optional(number, 10)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, strategy in var.strategies : strategy != null && can(regex("^[a-z0-9][a-z0-9-]*$", name)) && length("${var.application}-${var.environment}-${var.name}-${name}") <= 64 && length(try(coalesce(strategy.description, "-"), "-")) <= 1024])
    error_message = "strategies must not be null, names have lowercase letters, digits and -, <application>-<environment>-<name>-<strategy> is at most 64 characters, and a description at most 1024. Got ${join(", ", keys(var.strategies))}."
  }

  validation {
    condition     = alltrue([for strategy in values(var.strategies) : try(alltrue([for minutes in [strategy.duration_minutes, strategy.bake_minutes] : minutes >= 0 && minutes <= 1440 && floor(minutes) == minutes]) && strategy.growth_percent >= 1 && strategy.growth_percent <= 100 && contains(["EXPONENTIAL", "LINEAR"], strategy.growth_type), false)])
    error_message = "strategies need duration_minutes and bake_minutes as whole numbers from 0 to 1440, growth_percent from 1 to 100, and growth_type LINEAR or EXPONENTIAL. Got ${jsonencode(var.strategies)}."
  }
}

variable "extensions" {
  description = "Extra steps during a deployment, by your own label. arn uses an extension that exists, such as one of AWS. functions (action point to Lambda function ARN) and notify (action point to the ARN of an SNS topic, SQS queue or the default event bus) make an own one. parameters go to it. attach_to is application (default), environment/<name> or profile/<name>."
  type = map(object({
    arn         = optional(string, null)
    description = optional(string, null)
    functions   = optional(map(string), {})
    notify      = optional(map(string), {})
    parameters  = optional(map(string), {})
    attach_to   = optional(set(string), ["application"])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, extension in var.extensions : extension != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-${label}") <= 57 && length(label) <= 24 && length(try(coalesce(extension.description, "-"), "-")) <= 1024])
    error_message = "extensions must not be null, labels start with a lowercase letter and have at most 24 lowercase letters, digits and -, <application>-<environment>-<name>-<label> is at most 57 characters, and a description at most 1024. Got ${join(", ", keys(var.extensions))}."
  }

  validation {
    condition     = alltrue([for extension in values(var.extensions) : try((extension.arn != null) == (length(extension.functions) + length(extension.notify) == 0) && (extension.arn == null || extension.description == null && can(regex("^arn:aws[a-z-]*:appconfig:[a-z0-9-]+:([0-9]{12})?:extension/[A-Za-z0-9.-]+/[0-9]+$", extension.arn))), false)])
    error_message = "extensions need either arn, the ARN of an extension with its version and without a description, or functions and notify. Got ${jsonencode({ for label, extension in var.extensions : label => try(extension.arn, null) })}."
  }

  validation {
    condition = alltrue([for extension in values(var.extensions) : try(
      length(setsubtract(keys(extension.functions), ["AT_DEPLOYMENT_TICK", "ON_DEPLOYMENT_BAKING", "ON_DEPLOYMENT_COMPLETE", "ON_DEPLOYMENT_ROLLED_BACK", "ON_DEPLOYMENT_START", "ON_DEPLOYMENT_STEP", "PRE_CREATE_HOSTED_CONFIGURATION_VERSION", "PRE_START_DEPLOYMENT"])) == 0 &&
      length(setsubtract(keys(extension.notify), ["ON_DEPLOYMENT_BAKING", "ON_DEPLOYMENT_COMPLETE", "ON_DEPLOYMENT_ROLLED_BACK", "ON_DEPLOYMENT_START", "ON_DEPLOYMENT_STEP"])) == 0 &&
      length(setintersection(keys(extension.functions), keys(extension.notify))) == 0 && length(extension.functions) + length(extension.notify) <= 5, false
    )])
    error_message = "extensions[*].functions takes the action points PRE_CREATE_HOSTED_CONFIGURATION_VERSION, PRE_START_DEPLOYMENT, AT_DEPLOYMENT_TICK and ON_DEPLOYMENT_START, _STEP, _BAKING, _COMPLETE and _ROLLED_BACK, notify only those with ON_, each one once, and at most 5. Got ${jsonencode({ for label, extension in var.extensions : label => try(concat(keys(extension.functions), keys(extension.notify)), null) })}."
  }

  validation {
    condition = alltrue([for extension in values(var.extensions) : try(
      alltrue([for arn in values(extension.functions) : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]{1,64}(:[A-Za-z0-9_-]{1,128})?$", arn))]) &&
      alltrue([for arn in values(extension.notify) : can(regex("^arn:aws[a-z-]*:(sns|sqs):[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", arn)) || can(regex("^arn:aws[a-z-]*:events:[a-z0-9-]+:[0-9]{12}:event-bus/default$", arn))]), false
    )])
    error_message = "extensions[*].functions need ARNs of Lambda functions, and notify ARNs of an SNS topic, an SQS queue (no FIFO) or the default event bus."
  }

  validation {
    condition     = alltrue([for extension in values(var.extensions) : try(length(extension.parameters) <= 10 && alltrue([for key, value in extension.parameters : can(regex("^[^/#:\\n]{1,64}$", key)) && try(length(value) >= 1 && length(value) <= 2048, false)]), false)])
    error_message = "extensions[*].parameters takes at most 10 entries, with names of 1 to 64 characters without / # and :, and values of 1 to 2048 characters."
  }

  validation {
    condition     = alltrue([for extension in values(var.extensions) : try(length(extension.attach_to) > 0 && length(setsubtract(extension.attach_to, concat(["application"], [for name in keys(var.environments) : "environment/${name}"], [for name in keys(var.profiles) : "profile/${name}"]))) == 0, false)])
    error_message = "extensions[*].attach_to takes application, environment/<key of environments> and profile/<key of profiles>, at least one. Got ${jsonencode({ for label, extension in var.extensions : label => try(extension.attach_to, null) })}."
  }
}

variable "roles" {
  description = "The roles that AppConfig needs. The module makes each one only when it is in use: retrieval reads s3, parameter and secret, monitor reads the alarms, extension calls the functions. managed_policy_arns and permissions_boundary_arn extend a role; role = { arn } uses your own. retrieval.kms_key_arns are the keys of your sources, when they are not kms_key_arn."
  type = object({
    retrieval = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
      kms_key_arns             = optional(list(string), [])
    }), {})
    monitor = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    extension = optional(object({
      role                     = optional(object({ arn = string }), null)
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for settings in values(var.roles) : settings.role == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", settings.role.arn))])
    error_message = "roles[*].role.arn must be the ARN of an IAM role."
  }

  validation {
    condition     = alltrue([for settings in values(var.roles) : settings.role == null || length(settings.managed_policy_arns) == 0 && settings.permissions_boundary_arn == null]) && (var.roles.retrieval.role == null || length(var.roles.retrieval.kms_key_arns) == 0)
    error_message = "roles[*].managed_policy_arns, permissions_boundary_arn and kms_key_arns belong to the role of the module. Leave them out together with role."
  }

  validation {
    condition     = alltrue([for settings in values(var.roles) : alltrue([for arn in concat(settings.managed_policy_arns, settings.permissions_boundary_arn == null ? [] : [settings.permissions_boundary_arn]) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])])
    error_message = "roles[*].managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }

  validation {
    condition     = alltrue([for arn in var.roles.retrieval.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", arn))]) && (length(var.roles.retrieval.kms_key_arns) == 0 || var.encryption == "customer_key")
    error_message = "roles.retrieval.kms_key_arns must be KMS key ARNs, and needs encryption customer_key: AWS deploys a source with your key only when the deployment has one too."
  }
}

variable "alerts" {
  description = "Messages about deployments to an SNS topic, by your own label, off by default. events: rolled_back (default), started, completed. environments limits it, all by default. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["rolled_back"])
    environments  = optional(set(string), [])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-appconfig-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-appconfig-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["completed", "rolled_back", "started"])) == 0 && length(setsubtract(alert.environments, keys(var.environments))) == 0, false)])
    error_message = "alerts[*].events takes rolled_back, started and completed, at least one, and environments only keys of environments. Got ${jsonencode({ for label, alert in var.alerts : label => { events = try(alert.events, null), environments = try(alert.environments, null) } })}."
  }
}
