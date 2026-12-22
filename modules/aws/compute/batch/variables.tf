variable "application" {
  description = "Application name. First part of every rendered name and the Application tag. Letters, digits, hyphens and underscores."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, hyphens or underscores."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is \"${var.environment}\". Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Name part. Batch resources are named <application>-<environment>-<name>-<key>. Letters, digits, hyphens and underscores. Validated, not truncated: the rendered prefix is at most 86 characters, so a child name with a key fits in 128."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, hyphens or underscores."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 86
    error_message = "The rendered prefix \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 86, so a child name with a 41-character key fits in 128. Shorten application or name."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags. At most 46. Provider default_tags count against the same 50-tag AWS limit."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts the module's CloudWatch log group. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "logs" {
  description = "Job log group /aws/batch/<application>-<environment>-<name>, encrypted with kms_key_arn. Each job definition writes to a stream prefixed with its key."
  type = object({
    retention_in_days = optional(number, 30)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logs.retention_in_days >= 1 && var.logs.retention_in_days <= 3653
    error_message = "logs.retention_in_days is ${var.logs.retention_in_days}. Allowed: 1 to 3653."
  }
}

variable "compute_environments" {
  description = "Fargate compute environments keyed by key. Batch manages the capacity; the module creates no subnets, security groups or service role. Named <application>-<environment>-<name>-<key>."
  type = map(object({
    subnets            = list(string)
    security_group_ids = list(string)
    max_vcpus          = optional(number, 16)
    fargate_spot       = optional(bool, false)
    state              = optional(string, "ENABLED")
    service_role_arn   = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.compute_environments) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "A compute_environments key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition     = alltrue([for env in values(var.compute_environments) : length(env.subnets) > 0 && alltrue([for id in env.subnets : can(regex("^subnet-[0-9a-f]{8}([0-9a-f]{9})?$", id))])])
    error_message = "compute_environments subnets must be a non-empty list of subnet IDs (subnet-<hex>)."
  }

  validation {
    condition     = alltrue([for env in values(var.compute_environments) : length(env.security_group_ids) > 0 && alltrue([for id in env.security_group_ids : can(regex("^sg-[0-9a-f]{8}([0-9a-f]{9})?$", id))])])
    error_message = "compute_environments security_group_ids must be a non-empty list of security group IDs (sg-<hex>). Default-deny rules are the caller's; the module does not create groups."
  }

  validation {
    condition     = alltrue([for env in values(var.compute_environments) : env.max_vcpus >= 1 && env.max_vcpus == floor(env.max_vcpus)])
    error_message = "compute_environments max_vcpus must be a whole number of at least 1."
  }

  validation {
    condition     = alltrue([for env in values(var.compute_environments) : contains(["ENABLED", "DISABLED"], env.state)])
    error_message = "compute_environments state must be ENABLED or DISABLED."
  }

  validation {
    condition     = alltrue([for env in values(var.compute_environments) : env.service_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", env.service_role_arn))])
    error_message = "compute_environments service_role_arn must be an IAM role ARN or null."
  }
}

variable "scheduling_policies" {
  description = "Fair-share scheduling policies keyed by key, referenced by job queues. Named <application>-<environment>-<name>-<key>."
  type = map(object({
    share_decay_seconds = optional(number, 3600)
    share_distribution = optional(list(object({
      share_identifier = string
      weight_factor    = optional(number, 1)
    })), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.scheduling_policies) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "A scheduling_policies key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition     = alltrue([for policy in values(var.scheduling_policies) : policy.share_decay_seconds >= 0 && policy.share_decay_seconds <= 604800])
    error_message = "scheduling_policies share_decay_seconds must be 0 to 604800."
  }
}

variable "job_queues" {
  description = "Job queues keyed by key. compute_environment_keys are ordered by list position (order 0 first). scheduling_policy_key names an entry in scheduling_policies."
  type = map(object({
    priority                 = number
    compute_environment_keys = list(string)
    scheduling_policy_key    = optional(string, null)
    state                    = optional(string, "ENABLED")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.job_queues) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "A job_queues key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition     = alltrue([for queue in values(var.job_queues) : queue.priority >= 0 && queue.priority <= 1000 && queue.priority == floor(queue.priority)])
    error_message = "job_queues priority must be a whole number from 0 to 1000."
  }

  validation {
    condition     = alltrue([for queue in values(var.job_queues) : length(queue.compute_environment_keys) > 0 && alltrue([for key in queue.compute_environment_keys : contains(keys(var.compute_environments), key)])])
    error_message = "job_queues compute_environment_keys must be non-empty and each must match a key in compute_environments."
  }

  validation {
    condition     = alltrue([for queue in values(var.job_queues) : queue.scheduling_policy_key == null || contains(keys(var.scheduling_policies), queue.scheduling_policy_key)])
    error_message = "job_queues scheduling_policy_key must match a key in scheduling_policies, or be null."
  }

  validation {
    condition     = alltrue([for queue in values(var.job_queues) : contains(["ENABLED", "DISABLED"], queue.state)])
    error_message = "job_queues state must be ENABLED or DISABLED."
  }
}

variable "job_definitions" {
  description = "Fargate container job definitions keyed by key. Secrets are maps of container env name to a Secrets Manager or SSM Parameter Store ARN. Values are never passed in plain text. Named <application>-<environment>-<name>-<key>."
  type = map(object({
    image                    = string
    command                  = optional(list(string), [])
    vcpu                     = optional(number, 0.25)
    memory_mib               = optional(number, 512)
    ephemeral_storage_gib    = optional(number, 21)
    environment              = optional(map(string), {})
    secrets                  = optional(map(string), {})
    job_role_arn             = optional(string, null)
    assign_public_ip         = optional(bool, false)
    readonly_root_filesystem = optional(bool, true)
    platform_version         = optional(string, "LATEST")
    retry_attempts           = optional(number, 1)
    timeout_seconds          = optional(number, 3600)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.job_definitions) : can(regex("^[a-z][a-z0-9-]{0,40}$", key))])
    error_message = "A job_definitions key is invalid. Allowed: lowercase letters, digits and hyphens, starting with a letter, at most 41 characters."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : contains([0.25, 0.5, 1, 2, 4, 8, 16], definition.vcpu)])
    error_message = "job_definitions vcpu must be one of 0.25, 0.5, 1, 2, 4, 8 or 16 (Fargate sizes)."
  }

  validation {
    condition = alltrue([for definition in values(var.job_definitions) : contains(lookup({
      "0.25" = [512, 1024, 2048]
      "0.5"  = [1024, 2048, 3072, 4096]
      "1"    = [2048, 3072, 4096, 5120, 6144, 7168, 8192]
      "2"    = [4096, 5120, 6144, 7168, 8192, 9216, 10240, 11264, 12288, 13312, 14336, 15360, 16384]
      "4"    = [8192, 9216, 10240, 11264, 12288, 13312, 14336, 15360, 16384, 17408, 18432, 19456, 20480, 21504, 22528, 23552, 24576, 25600, 26624, 27648, 28672, 29696, 30720]
      "8"    = [16384, 20480, 24576, 28672, 32768, 36864, 40960, 45056, 49152, 53248, 57344, 61440]
      "16"   = [32768, 40960, 49152, 57344, 65536, 73728, 81920, 90112, 98304, 106496, 114688, 122880]
    }, tostring(definition.vcpu), []), definition.memory_mib)])
    error_message = "job_definitions memory_mib is not valid for its vcpu. Allowed pairs follow the Fargate task size table: for example 0.25 vCPU with 512, 1024 or 2048 MiB, and 1 vCPU with 2048 to 8192 MiB in 1024 MiB steps."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : definition.ephemeral_storage_gib >= 21 && definition.ephemeral_storage_gib <= 200 && definition.ephemeral_storage_gib == floor(definition.ephemeral_storage_gib)])
    error_message = "job_definitions ephemeral_storage_gib must be a whole number from 21 to 200."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : definition.image != "" && length(definition.image) <= 255])
    error_message = "job_definitions image must be a non-empty image URI of at most 255 characters."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : definition.retry_attempts >= 1 && definition.retry_attempts <= 10])
    error_message = "job_definitions retry_attempts must be 1 to 10."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : definition.timeout_seconds >= 60])
    error_message = "job_definitions timeout_seconds must be at least 60."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : definition.job_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", definition.job_role_arn))])
    error_message = "job_definitions job_role_arn must be an IAM role ARN or null. The role is referenced; the module creates no job role."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : alltrue([for name, arn in definition.secrets : can(regex("^[A-Za-z_][A-Za-z0-9_]{0,127}$", name)) && (can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn)) || can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+$", arn)))])])
    error_message = "job_definitions secrets must map an environment variable name to a Secrets Manager secret ARN or an SSM parameter ARN. Plain values are not accepted here."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : alltrue([for name, value in definition.environment : can(regex("^[A-Za-z_][A-Za-z0-9_]{0,127}$", name))])])
    error_message = "job_definitions environment names must be valid environment variable names."
  }

  validation {
    condition     = alltrue([for definition in values(var.job_definitions) : contains(["LATEST"], definition.platform_version) || can(regex("^1\\.[0-9]\\.[0-9]+$", definition.platform_version))])
    error_message = "job_definitions platform_version must be LATEST or a Fargate platform version such as 1.4.0."
  }
}
