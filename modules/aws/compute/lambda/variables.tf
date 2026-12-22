variable "application" {
  description = "Application label, first part of the function name <application>-<environment>-<name> and the Application tag. Letters, digits, _ and - only (the Lambda function name character set)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is \"${var.application}\". Allowed: one or more letters, digits, _ or - (the Lambda function name character set)."
  }

  # The module's security group is named <application>-<environment>-<name>; EC2 rejects a group
  # name that starts with sg-.
  validation {
    condition     = var.network == null || !startswith(lower(var.application), "sg-")
    error_message = "application is \"${var.application}\" and network is set, so the security group name <application>-<environment>-<name> would start with sg-. Allowed: an application that does not start with sg- (EC2 CreateSecurityGroup)."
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
  description = "Component name, last part of the function name <application>-<environment>-<name>. Letters, digits, _ and - only. The rendered name must be at most 64 characters (it is validated, not truncated, because the function name is ForceNew and is part of the log group name)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is \"${var.name}\". Allowed: one or more letters, digits, _ or - (the Lambda function name character set)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The function name \"${var.application}-${var.environment}-${var.name}\" is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 64 characters for <application>-<environment>-<name> (CreateFunction FunctionName)."
  }
}

variable "tags" {
  description = "Additional tags for every taggable resource. At most 46 entries. Caller tags are merged first; Application, Environment, Name and ManagedBy are merged last and cannot be overridden."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 tags per resource and the module adds 4)."
  }
}

variable "kms_key_arn" {
  description = "ARN or key ID of the customer managed KMS key that encrypts every resource this module creates: environment variables, SnapStart snapshots, the Zip source package (source_kms_key_arn), durable execution state, event source mapping filter criteria and the log group. Key ARN or key ID; aliases and AWS managed keys are not accepted. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, and in the caller's account, Region and partition. Required. Create the key with security/kms at the root of your stack and pass its arn."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the execution role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN arn:<partition>:iam::<aws or account>:policy/<path><name>."
  }
}

variable "package" {
  description = "Deployment package. Set exactly one source: image_uri (private ECR image in the function's Region, tag or @sha256 digest; package type Image), filename (local .zip) or s3_bucket with s3_key (and optional s3_object_version). Zip packages need runtime and handler; Image packages reject both. image_config applies to Image only; source_code_hash to Zip only. Terraform owns the code reference: changes made outside Terraform show as drift."
  type = object({
    image_uri = optional(string)
    image_config = optional(object({
      command           = optional(list(string))
      entry_point       = optional(list(string))
      working_directory = optional(string)
    }))
    filename          = optional(string)
    source_code_hash  = optional(string)
    s3_bucket         = optional(string)
    s3_key            = optional(string)
    s3_object_version = optional(string)
    runtime           = optional(string)
    handler           = optional(string)
  })
  nullable = false

  validation {
    condition     = length([for source in [var.package.image_uri, var.package.filename, var.package.s3_bucket] : source if source != null]) == 1
    error_message = "package sets ${length([for source in [var.package.image_uri, var.package.filename, var.package.s3_bucket] : source if source != null])} sources (image_uri = ${coalesce(var.package.image_uri, "null")}, filename = ${coalesce(var.package.filename, "null")}, s3_bucket = ${coalesce(var.package.s3_bucket, "null")}). Allowed: exactly one of image_uri, filename, s3_bucket."
  }

  validation {
    condition     = (var.package.s3_bucket == null) == (var.package.s3_key == null) && (var.package.s3_object_version == null || var.package.s3_bucket != null)
    error_message = "package has s3_bucket = ${coalesce(var.package.s3_bucket, "null")}, s3_key = ${coalesce(var.package.s3_key, "null")}, s3_object_version = ${coalesce(var.package.s3_object_version, "null")}. Allowed: s3_bucket and s3_key together; s3_object_version only with s3_bucket."
  }

  validation {
    condition     = var.package.image_uri == null ? var.package.runtime != null && var.package.handler != null : var.package.runtime == null && var.package.handler == null
    error_message = "package is a ${var.package.image_uri == null ? "Zip" : "Image"} package with runtime = ${coalesce(var.package.runtime, "null")} and handler = ${coalesce(var.package.handler, "null")}. Allowed: runtime and handler both set for a Zip package; both null for an Image package."
  }

  validation {
    condition     = (var.package.image_config == null || var.package.image_uri != null) && (var.package.source_code_hash == null || var.package.image_uri == null)
    error_message = "package sets ${join(" and ", compact([var.package.image_config != null && var.package.image_uri == null ? "image_config without image_uri" : "", var.package.source_code_hash != null && var.package.image_uri != null ? "source_code_hash with image_uri" : ""]))}. Allowed: image_config only with image_uri; source_code_hash only with a Zip package (filename or s3_bucket)."
  }

  validation {
    condition     = var.package.image_uri == null ? true : can(regex("^[0-9]{12}\\.dkr\\.ecr\\.[a-z0-9-]+\\.amazonaws\\.com(\\.cn)?/(([a-z0-9]+([._-][a-z0-9]+)*/)*[a-z0-9]+([._-][a-z0-9]+)*)(:[A-Za-z0-9_][A-Za-z0-9._-]{0,127}|@sha256:[0-9a-f]{64})$", var.package.image_uri))
    error_message = "package.image_uri is \"${coalesce(var.package.image_uri, "null")}\". Allowed: a private Amazon ECR image URI <account>.dkr.ecr.<region>.amazonaws.com/<repository>:<tag> or <repository>@sha256:<64 hex digest>."
  }

  validation {
    condition     = var.package.runtime == null ? true : can(regex("^[a-z0-9.]+$", var.package.runtime))
    error_message = "package.runtime is \"${coalesce(var.package.runtime, "null")}\". Allowed: a Lambda runtime identifier such as python3.13, nodejs22.x, java21, dotnet8 or provided.al2023."
  }
}

variable "function" {
  description = "Function settings. description (null); architecture (x86_64 or arm64); memory_size (128 MB, 128 to 10240, or 2048 to 32768 with capacity_provider); timeout (30 s, 1 to 1800, or up to 5400 with capacity_provider); ephemeral_storage_mb (512, 512 to 10240); environment_variables (non-secret configuration only; stored in state); layers (at most 5 layer version ARNs); reserved_concurrent_executions (-1 = unreserved); tracing_mode (PassThrough or Active); snap_start (false); recursive_loop (Terminate or Allow); runtime_management (null = AWS default Auto); durable (null, or execution_timeout and retention_period); file_system (null, or an EFS access point ARN and a /mnt/ path; needs network)."
  type = object({
    description                    = optional(string)
    architecture                   = optional(string, "x86_64")
    memory_size                    = optional(number, 128)
    timeout                        = optional(number, 30)
    ephemeral_storage_mb           = optional(number, 512)
    environment_variables          = optional(map(string), {})
    layers                         = optional(list(string), [])
    reserved_concurrent_executions = optional(number, -1)
    tracing_mode                   = optional(string, "PassThrough")
    snap_start                     = optional(bool, false)
    recursive_loop                 = optional(string, "Terminate")
    runtime_management = optional(object({
      update_runtime_on   = optional(string, "Auto")
      runtime_version_arn = optional(string)
    }))
    durable = optional(object({
      execution_timeout = number
      retention_period  = optional(number, 14)
    }))
    file_system = optional(object({
      access_point_arn = string
      local_mount_path = string
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = floor(var.function.memory_size) == var.function.memory_size && var.function.memory_size >= 128 && var.function.memory_size <= (var.capacity_provider == null ? 10240 : 32768) && (var.capacity_provider == null || var.function.memory_size >= 2048)
    error_message = "function.memory_size is ${var.function.memory_size}. Allowed: a whole number of MB from ${var.capacity_provider == null ? "128 to 10240 (no capacity_provider)" : "2048 to 32768 (with capacity_provider)"}."
  }

  validation {
    condition     = floor(var.function.timeout) == var.function.timeout && var.function.timeout >= 1 && var.function.timeout <= (var.capacity_provider == null ? 1800 : 5400)
    error_message = "function.timeout is ${var.function.timeout}. Allowed: a whole number of seconds from 1 to ${var.capacity_provider == null ? "1800 (no capacity_provider)" : "5400 (with capacity_provider)"}."
  }

  validation {
    condition     = floor(var.function.ephemeral_storage_mb) == var.function.ephemeral_storage_mb && var.function.ephemeral_storage_mb >= 512 && var.function.ephemeral_storage_mb <= 10240
    error_message = "function.ephemeral_storage_mb is ${var.function.ephemeral_storage_mb}. Allowed: a whole number of MB from 512 to 10240."
  }

  validation {
    condition     = contains(["x86_64", "arm64"], var.function.architecture)
    error_message = "function.architecture is \"${var.function.architecture}\". Allowed: x86_64, arm64."
  }

  validation {
    condition     = length(var.function.layers) <= 5 && alltrue([for layer in var.function.layers : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[A-Za-z0-9_-]{1,140}:[0-9]+$", layer))])
    error_message = "function.layers has ${length(var.function.layers)} entries; invalid: ${jsonencode([for layer in var.function.layers : layer if !can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:layer:[A-Za-z0-9_-]{1,140}:[0-9]+$", layer))])}. Allowed: at most 5 layer version ARNs arn:<partition>:lambda:<region>:<account>:layer:<name>:<version>."
  }

  validation {
    condition = alltrue([
      for key in keys(var.function.environment_variables) : can(regex("^[A-Za-z][A-Za-z0-9_]+$", key)) && !contains(local.reserved_environment_keys, key)
    ])
    error_message = "function.environment_variables keys ${jsonencode([for key in keys(var.function.environment_variables) : key if !can(regex("^[A-Za-z][A-Za-z0-9_]+$", key)) || contains(local.reserved_environment_keys, key)])} are invalid. Allowed: keys of at least 2 characters that start with a letter and use letters, digits and _, and are not reserved by Lambda (${join(", ", local.reserved_environment_keys)})."
  }

  validation {
    condition     = sum(concat([0], [for key, value in var.function.environment_variables : length(key) + length(value)])) <= 4096
    error_message = "function.environment_variables total ${sum(concat([0], [for key, value in var.function.environment_variables : length(key) + length(value)]))} characters of keys and values. Allowed: at most 4096 (Lambda limits the set to 4 KB)."
  }

  validation {
    condition     = floor(var.function.reserved_concurrent_executions) == var.function.reserved_concurrent_executions && var.function.reserved_concurrent_executions >= -1
    error_message = "function.reserved_concurrent_executions is ${var.function.reserved_concurrent_executions}. Allowed: a whole number, -1 (unreserved) or more; 0 stops all invocations."
  }

  validation {
    condition     = contains(["Active", "PassThrough"], var.function.tracing_mode) && contains(["Allow", "Terminate"], var.function.recursive_loop)
    error_message = "function.tracing_mode is \"${var.function.tracing_mode}\" and function.recursive_loop is \"${var.function.recursive_loop}\". Allowed: tracing_mode Active or PassThrough; recursive_loop Allow or Terminate."
  }

  validation {
    condition = !var.function.snap_start || (
      (var.package.image_uri != null || can(regex("^(java(1[1-9]|[2-9][0-9])|python3\\.(1[2-9]|[2-9][0-9])|dotnet([89]|[1-9][0-9]))$", coalesce(var.package.runtime, "none")))) &&
      var.function.ephemeral_storage_mb == 512 &&
      var.function.file_system == null
    )
    error_message = "function.snap_start = true with runtime = ${coalesce(var.package.runtime, "null")}, image_uri = ${coalesce(var.package.image_uri, "null")}, ephemeral_storage_mb = ${var.function.ephemeral_storage_mb}, file_system = ${var.function.file_system == null ? "null" : "set"}. Allowed: a container image (its base image must be Java 11 or later, Python 3.12 or later or .NET 8 or later; not checked at plan) or a Zip package with runtime Java 11 or later, Python 3.12 or later or .NET 8 or later; ephemeral_storage_mb = 512 and no file_system (Lambda SnapStart supported features; provisioned concurrency is checked on provisioned_concurrency)."
  }

  validation {
    condition     = var.function.durable == null ? true : floor(var.function.durable.execution_timeout) == var.function.durable.execution_timeout && var.function.durable.execution_timeout >= 1 && var.function.durable.execution_timeout <= 31622400 && floor(var.function.durable.retention_period) == var.function.durable.retention_period && var.function.durable.retention_period >= 1 && var.function.durable.retention_period <= 90
    error_message = "function.durable is ${jsonencode(var.function.durable)}. Allowed: execution_timeout a whole number of seconds from 1 to 31622400; retention_period a whole number of days from 1 to 90."
  }

  validation {
    condition = var.function.runtime_management == null ? true : (
      contains(["Auto", "FunctionUpdate", "Manual"], var.function.runtime_management.update_runtime_on) &&
      (var.function.runtime_management.update_runtime_on == "Manual") == (var.function.runtime_management.runtime_version_arn != null) &&
      var.package.image_uri == null
    )
    error_message = "function.runtime_management is ${jsonencode(var.function.runtime_management)} for a ${var.package.image_uri == null ? "Zip" : "Image"} package. Allowed: update_runtime_on Auto, FunctionUpdate or Manual; runtime_version_arn set exactly when update_runtime_on = Manual; only for Zip packages (container images manage their own runtime)."
  }

  validation {
    condition     = var.function.runtime_management == null ? true : var.function.runtime_management.runtime_version_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+::runtime:[0-9a-f]{64}$", var.function.runtime_management.runtime_version_arn))
    error_message = "function.runtime_management.runtime_version_arn is \"${try(coalesce(var.function.runtime_management.runtime_version_arn, "null"), "null")}\". Allowed: a runtime version ARN arn:<partition>:lambda:<region>::runtime:<64 hex>."
  }

  validation {
    condition = var.function.file_system == null ? true : (
      can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]{8,40}$", var.function.file_system.access_point_arn)) &&
      can(regex("^/mnt/[0-9A-Za-z_.-]+$", var.function.file_system.local_mount_path)) &&
      length(var.function.file_system.local_mount_path) <= 160 &&
      var.network != null
    )
    error_message = "function.file_system is ${jsonencode(var.function.file_system)} with network ${var.network == null ? "null" : "set"}. Allowed: access_point_arn an EFS access point ARN arn:<partition>:elasticfilesystem:<region>:<account>:access-point/fsap-<id>; local_mount_path matching ^/mnt/[0-9A-Za-z_.-]+$ (at most 160 characters); network set (Lambda reaches EFS through the VPC)."
  }
}

variable "network" {
  description = "VPC attachment. null (default) runs the function outside a VPC. When set, the module creates its own security group <application>-<environment>-<name> with no ingress and no egress unless egress_rules are given, and attaches it plus additional_security_group_ids (at most 4). subnet_ids: 1 to 16 subnets of vpc_id (at least two AZs while ha.multi_az). ipv6_allowed_for_dual_stack needs dual-stack subnets. replacement_security_group_ids (for example the VPC default group) are swapped in before destroy so lingering ENIs do not block the group delete."
  type = object({
    vpc_id                        = string
    subnet_ids                    = list(string)
    additional_security_group_ids = optional(list(string), [])
    ipv6_allowed_for_dual_stack   = optional(bool, false)
    egress_rules = optional(map(object({
      ip_protocol                  = optional(string, "tcp")
      from_port                    = optional(number)
      to_port                      = optional(number)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
      description                  = optional(string)
    })), {})
    replacement_security_group_ids = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.network == null ? true : can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id is \"${try(var.network.vpc_id, "null")}\". Allowed: a VPC ID vpc-<8 or 17 hex>."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 1 && length(var.network.subnet_ids) <= 16 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids) && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids is ${try(jsonencode(var.network.subnet_ids), "null")}. Allowed: 1 to 16 distinct subnet IDs subnet-<8 or 17 hex>."
  }

  validation {
    condition = var.network == null ? true : (
      length(var.network.additional_security_group_ids) <= 4 &&
      alltrue([for id in concat(var.network.additional_security_group_ids, var.network.replacement_security_group_ids) : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    )
    error_message = "network.additional_security_group_ids is ${try(jsonencode(var.network.additional_security_group_ids), "null")} and network.replacement_security_group_ids is ${try(jsonencode(var.network.replacement_security_group_ids), "null")}. Allowed: security group IDs sg-<8 or 17 hex>; at most 4 additional groups (Lambda allows 5 per function and the module adds one)."
  }

  validation {
    condition = var.network == null ? true : alltrue([
      for rule in values(var.network.egress_rules) : length([for destination in [rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.referenced_security_group_id] : destination if destination != null]) == 1
    ])
    error_message = "network.egress_rules ${try(jsonencode([for key, rule in var.network.egress_rules : key if length([for destination in [rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.referenced_security_group_id] : destination if destination != null]) != 1]), "[]")} do not set exactly one destination. Allowed: exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id per rule."
  }

  validation {
    condition = var.network == null ? true : alltrue([
      for rule in values(var.network.egress_rules) : rule.ip_protocol == "-1" ? rule.from_port == null && rule.to_port == null : rule.from_port != null && rule.to_port != null
    ])
    error_message = "network.egress_rules ${try(jsonencode([for key, rule in var.network.egress_rules : key if rule.ip_protocol == "-1" ? !(rule.from_port == null && rule.to_port == null) : !(rule.from_port != null && rule.to_port != null)]), "[]")} have invalid ports. Allowed: from_port and to_port both set unless ip_protocol is -1 (all traffic), where both are null."
  }

  validation {
    condition = var.network == null ? true : alltrue([
      for rule in values(var.network.egress_rules) : (rule.cidr_ipv4 == null || can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null || can(cidrhost(rule.cidr_ipv6, 0)) && can(regex(":", coalesce(rule.cidr_ipv6, "")))) && (rule.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", rule.referenced_security_group_id)))
    ])
    error_message = "network.egress_rules ${try(jsonencode([for key, rule in var.network.egress_rules : key if !((rule.cidr_ipv4 == null || can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null || can(cidrhost(rule.cidr_ipv6, 0)) && can(regex(":", coalesce(rule.cidr_ipv6, "")))) && (rule.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", rule.referenced_security_group_id))))]), "[]")} have an invalid destination. Allowed: cidr_ipv4 an IPv4 CIDR, cidr_ipv6 an IPv6 CIDR, prefix_list_id pl-<hex>, referenced_security_group_id sg-<hex>."
  }
}

variable "ha" {
  description = "High availability. multi_az (default true): a VPC function needs subnets in at least two Availability Zones. No effect without network; Lambda runs in several AZs of the Region on its own."
  type = object({
    multi_az = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "logging" {
  description = "Log group /aws/lambda/<function name>, always created and encrypted with kms_key_arn. retention_in_days (14; a CloudWatch Logs value, 0 = never expire), log_group_class (STANDARD or INFREQUENT_ACCESS), deletion_protection_enabled (false), log_format (JSON or Text), application_log_level (TRACE, DEBUG, INFO, WARN, ERROR, FATAL) and system_log_level (DEBUG, INFO, WARN), both JSON only."
  type = object({
    retention_in_days           = optional(number, 14)
    log_group_class             = optional(string, "STANDARD")
    deletion_protection_enabled = optional(bool, false)
    log_format                  = optional(string, "JSON")
    application_log_level       = optional(string)
    system_log_level            = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logging.retention_in_days)
    error_message = "logging.retention_in_days is ${var.logging.retention_in_days}. Allowed: 0 (never expire), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }

  validation {
    condition     = contains(["STANDARD", "INFREQUENT_ACCESS"], var.logging.log_group_class)
    error_message = "logging.log_group_class is \"${var.logging.log_group_class}\". Allowed: STANDARD, INFREQUENT_ACCESS."
  }

  validation {
    condition = contains(["JSON", "Text"], var.logging.log_format) && (
      var.logging.log_format == "JSON" || (var.logging.application_log_level == null && var.logging.system_log_level == null)
      ) && (
      var.logging.application_log_level == null || contains(["TRACE", "DEBUG", "INFO", "WARN", "ERROR", "FATAL"], coalesce(var.logging.application_log_level, "none"))
      ) && (
      var.logging.system_log_level == null || contains(["DEBUG", "INFO", "WARN"], coalesce(var.logging.system_log_level, "none"))
    )
    error_message = "logging has log_format = ${var.logging.log_format}, application_log_level = ${coalesce(var.logging.application_log_level, "null")}, system_log_level = ${coalesce(var.logging.system_log_level, "null")}. Allowed: log_format JSON or Text; levels only with JSON; application_log_level TRACE, DEBUG, INFO, WARN, ERROR or FATAL; system_log_level DEBUG, INFO or WARN."
  }
}

variable "role" {
  description = "Execution role extras, passed to security/iam/role. inline_policies: policy name to JSON policy document; managed_policy_arns: stable key to IAM policy ARN. The role is exclusive: policies not listed here or generated by the module are removed on apply. Generated policy names are reserved: logs, vpc, tracing, event_sources, failure_destination, async_success, ecr_pull, durable."
  type = object({
    inline_policies     = optional(map(string), {})
    managed_policy_arns = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(setintersection(keys(var.role.inline_policies), local.reserved_policy_names)) == 0
    error_message = "role.inline_policies keys ${jsonencode(setintersection(keys(var.role.inline_policies), local.reserved_policy_names))} are reserved for the policies the module generates. Allowed: any other name; reserved: ${join(", ", local.reserved_policy_names)}."
  }

  validation {
    condition     = alltrue([for policy in values(var.role.inline_policies) : try(can(jsondecode(policy)) && startswith(trimspace(policy), "{"), false)])
    error_message = "role.inline_policies values ${jsonencode([for key, policy in var.role.inline_policies : key if !try(can(jsondecode(policy)) && startswith(trimspace(policy), "{"), false)])} are not JSON objects. Allowed: a JSON policy document, for example from jsonencode or aws_iam_policy_document."
  }

  validation {
    condition     = alltrue([for arn in values(var.role.managed_policy_arns) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "role.managed_policy_arns ${jsonencode([for key, arn in var.role.managed_policy_arns : key if !can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])} are not IAM policy ARNs. Allowed: arn:<partition>:iam::<aws or account>:policy/<path><name>."
  }
}

variable "event_sources" {
  description = "Event source mappings keyed by a stable key (^[a-z][a-z0-9]{0,31}$; it becomes an IAM Sid). The type comes from arn: SQS queue, DynamoDB stream or Kinesis stream. Each source gets a least-privilege statement on its ARN and kms:Decrypt on kms_key_arn (default: the module key for SQS and Kinesis; none for DynamoDB unless set). SQS only: maximum_concurrency. Streams only: starting_position (TRIM_HORIZON), starting_position_timestamp (AT_TIMESTAMP, Kinesis), bisect_batch_on_function_error (true), maximum_retry_attempts (5), maximum_record_age_in_seconds (86400), parallelization_factor, tumbling_window_in_seconds, on_failure_destination_arn (overrides failure_destination). Stream mappings send failed batch metadata to the failure destination; SQS sources use the queue's own redrive policy."
  type = map(object({
    arn                                = string
    enabled                            = optional(bool, true)
    batch_size                         = optional(number)
    maximum_batching_window_in_seconds = optional(number)
    filter_patterns                    = optional(list(string), [])
    report_batch_item_failures         = optional(bool, false)
    kms_key_arn                        = optional(string)
    metrics                            = optional(list(string), [])
    maximum_concurrency                = optional(number)
    starting_position                  = optional(string)
    starting_position_timestamp        = optional(string)
    bisect_batch_on_function_error     = optional(bool)
    maximum_retry_attempts             = optional(number)
    maximum_record_age_in_seconds      = optional(number)
    parallelization_factor             = optional(number)
    tumbling_window_in_seconds         = optional(number)
    on_failure_destination_arn         = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.event_sources) : can(regex("^[a-z][a-z0-9]{0,31}$", key))])
    error_message = "event_sources keys ${jsonencode([for key in keys(var.event_sources) : key if !can(regex("^[a-z][a-z0-9]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9]{0,31}$ (the key becomes an IAM Sid, which allows only letters and digits)."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : length([for pattern in [local.arn_patterns.sqs, local.arn_patterns.dynamodb_stream, local.arn_patterns.kinesis_stream] : pattern if can(regex(pattern, source.arn))]) == 1
    ])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => source.arn if length([for pattern in [local.arn_patterns.sqs, local.arn_patterns.dynamodb_stream, local.arn_patterns.kinesis_stream] : pattern if can(regex(pattern, source.arn))]) != 1 })} have an unsupported arn. Allowed: an SQS queue ARN (arn:<partition>:sqs:<region>:<account>:<queue>), a DynamoDB stream ARN (arn:<partition>:dynamodb:<region>:<account>:table/<table>/stream/<label>) or a Kinesis stream ARN (arn:<partition>:kinesis:<region>:<account>:stream/<stream>)."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : can(regex(local.arn_patterns.sqs, source.arn)) ? alltrue([
        for value in [source.starting_position, source.starting_position_timestamp, source.bisect_batch_on_function_error, source.maximum_retry_attempts, source.maximum_record_age_in_seconds, source.parallelization_factor, source.tumbling_window_in_seconds, source.on_failure_destination_arn] : value == null
      ]) : source.maximum_concurrency == null
    ])
    error_message = "event_sources ${jsonencode([for key, source in var.event_sources : key if can(regex(local.arn_patterns.sqs, source.arn)) ? !alltrue([for value in [source.starting_position, source.starting_position_timestamp, source.bisect_batch_on_function_error, source.maximum_retry_attempts, source.maximum_record_age_in_seconds, source.parallelization_factor, source.tumbling_window_in_seconds, source.on_failure_destination_arn] : value == null]) : source.maximum_concurrency != null])} set fields of another source type. Allowed: maximum_concurrency only on SQS sources; starting_position, starting_position_timestamp, bisect_batch_on_function_error, maximum_retry_attempts, maximum_record_age_in_seconds, parallelization_factor, tumbling_window_in_seconds and on_failure_destination_arn only on DynamoDB and Kinesis sources."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : !can(regex(local.arn_patterns.sqs, source.arn)) ? true : (
        (source.batch_size == null ? true : floor(source.batch_size) == source.batch_size && source.batch_size >= 1 && source.batch_size <= (endswith(source.arn, ".fifo") ? 10 : 10000)) &&
        (source.maximum_batching_window_in_seconds == null ? true : floor(source.maximum_batching_window_in_seconds) == source.maximum_batching_window_in_seconds && source.maximum_batching_window_in_seconds >= 0 && source.maximum_batching_window_in_seconds <= (endswith(source.arn, ".fifo") ? 0 : 300)) &&
        (coalesce(source.batch_size, 10) <= 10 || coalesce(source.maximum_batching_window_in_seconds, 0) >= 1)
      )
    ])
    error_message = "SQS event_sources ${jsonencode({ for key, source in var.event_sources : key => { batch_size = source.batch_size, maximum_batching_window_in_seconds = source.maximum_batching_window_in_seconds, fifo = endswith(source.arn, ".fifo") } if can(regex(local.arn_patterns.sqs, source.arn)) })} include invalid batching. Allowed: FIFO queues batch_size 1 to 10 and maximum_batching_window_in_seconds 0 or null; standard queues batch_size 1 to 10000 and window 0 to 300; batch_size over 10 needs a window of at least 1 second."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : can(regex(local.arn_patterns.sqs, source.arn)) ? true : (
        (source.batch_size == null ? true : floor(source.batch_size) == source.batch_size && source.batch_size >= 1 && source.batch_size <= 10000) &&
        (source.maximum_batching_window_in_seconds == null ? true : floor(source.maximum_batching_window_in_seconds) == source.maximum_batching_window_in_seconds && source.maximum_batching_window_in_seconds >= 0 && source.maximum_batching_window_in_seconds <= 300)
      )
    ])
    error_message = "Stream event_sources ${jsonencode({ for key, source in var.event_sources : key => { batch_size = source.batch_size, maximum_batching_window_in_seconds = source.maximum_batching_window_in_seconds } if !can(regex(local.arn_patterns.sqs, source.arn)) })} include invalid batching. Allowed: batch_size 1 to 10000 and maximum_batching_window_in_seconds 0 to 300 for DynamoDB and Kinesis sources."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : length(source.filter_patterns) <= 5 && alltrue([for pattern in source.filter_patterns : length(pattern) <= 4096 && try(can(jsondecode(pattern)) && startswith(trimspace(pattern), "{"), false)])])
    error_message = "event_sources ${jsonencode([for key, source in var.event_sources : key if !(length(source.filter_patterns) <= 5 && alltrue([for pattern in source.filter_patterns : length(pattern) <= 4096 && try(can(jsondecode(pattern)) && startswith(trimspace(pattern), "{"), false)]))])} have invalid filter_patterns. Allowed: at most 5 patterns per source, each a JSON object of at most 4096 characters."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.maximum_concurrency == null ? true : floor(source.maximum_concurrency) == source.maximum_concurrency && source.maximum_concurrency >= 2 && source.maximum_concurrency <= 1000])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => source.maximum_concurrency if source.maximum_concurrency != null })} set maximum_concurrency. Allowed: a whole number from 2 to 1000."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : alltrue([
        source.parallelization_factor == null ? true : floor(source.parallelization_factor) == source.parallelization_factor && source.parallelization_factor >= 1 && source.parallelization_factor <= 10,
        source.tumbling_window_in_seconds == null ? true : floor(source.tumbling_window_in_seconds) == source.tumbling_window_in_seconds && source.tumbling_window_in_seconds >= 1 && source.tumbling_window_in_seconds <= 900,
        source.maximum_retry_attempts == null ? true : floor(source.maximum_retry_attempts) == source.maximum_retry_attempts && source.maximum_retry_attempts >= -1 && source.maximum_retry_attempts <= 10000,
        source.maximum_record_age_in_seconds == null ? true : floor(source.maximum_record_age_in_seconds) == source.maximum_record_age_in_seconds && (source.maximum_record_age_in_seconds == -1 || (source.maximum_record_age_in_seconds >= 60 && source.maximum_record_age_in_seconds <= 604800)),
      ])
    ])
    error_message = "event_sources ${jsonencode([for key, source in var.event_sources : key if !alltrue([source.parallelization_factor == null ? true : floor(source.parallelization_factor) == source.parallelization_factor && source.parallelization_factor >= 1 && source.parallelization_factor <= 10, source.tumbling_window_in_seconds == null ? true : floor(source.tumbling_window_in_seconds) == source.tumbling_window_in_seconds && source.tumbling_window_in_seconds >= 1 && source.tumbling_window_in_seconds <= 900, source.maximum_retry_attempts == null ? true : floor(source.maximum_retry_attempts) == source.maximum_retry_attempts && source.maximum_retry_attempts >= -1 && source.maximum_retry_attempts <= 10000, source.maximum_record_age_in_seconds == null ? true : floor(source.maximum_record_age_in_seconds) == source.maximum_record_age_in_seconds && (source.maximum_record_age_in_seconds == -1 || (source.maximum_record_age_in_seconds >= 60 && source.maximum_record_age_in_seconds <= 604800))])])} have out-of-range stream settings. Allowed: parallelization_factor 1 to 10; tumbling_window_in_seconds 1 to 900; maximum_retry_attempts -1 to 10000; maximum_record_age_in_seconds -1 or 60 to 604800 (whole numbers)."
  }

  validation {
    condition = alltrue([
      for source in values(var.event_sources) : (source.starting_position == null || contains(["TRIM_HORIZON", "LATEST", "AT_TIMESTAMP"], coalesce(source.starting_position, "none"))) && (
        source.starting_position == "AT_TIMESTAMP"
        ? can(regex(local.arn_patterns.kinesis_stream, source.arn)) && can(formatdate("YYYY", coalesce(source.starting_position_timestamp, "none")))
        : source.starting_position_timestamp == null
      )
    ])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => { starting_position = source.starting_position, starting_position_timestamp = source.starting_position_timestamp } if !((source.starting_position == null || contains(["TRIM_HORIZON", "LATEST", "AT_TIMESTAMP"], coalesce(source.starting_position, "none"))) && (source.starting_position == "AT_TIMESTAMP" ? can(regex(local.arn_patterns.kinesis_stream, source.arn)) && can(formatdate("YYYY", coalesce(source.starting_position_timestamp, "none"))) : source.starting_position_timestamp == null)) })} have an invalid starting position. Allowed: starting_position TRIM_HORIZON, LATEST or AT_TIMESTAMP; AT_TIMESTAMP only on Kinesis sources and with an RFC 3339 starting_position_timestamp; the timestamp only with AT_TIMESTAMP."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : length(setsubtract(source.metrics, ["EventCount", "ErrorCount"])) == 0])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => source.metrics if length(setsubtract(source.metrics, ["EventCount", "ErrorCount"])) > 0 })} request unsupported metrics. Allowed: EventCount, ErrorCount (KafkaMetrics applies to Kafka sources only)."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.on_failure_destination_arn == null ? true : (can(regex(local.arn_patterns.sqs, source.on_failure_destination_arn)) || can(regex(local.arn_patterns.sns, source.on_failure_destination_arn))) && !endswith(source.on_failure_destination_arn, ".fifo")])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => source.on_failure_destination_arn if source.on_failure_destination_arn != null })} set on_failure_destination_arn. Allowed: a standard SQS queue ARN or a standard SNS topic ARN (FIFO destinations are not supported)."
  }

  validation {
    condition     = alltrue([for source in values(var.event_sources) : source.kms_key_arn == null ? true : can(regex(local.arn_patterns.kms_key, source.kms_key_arn))])
    error_message = "event_sources ${jsonencode({ for key, source in var.event_sources : key => source.kms_key_arn if source.kms_key_arn != null && !can(regex(local.arn_patterns.kms_key, coalesce(source.kms_key_arn, "none"))) })} set kms_key_arn to something other than a key ARN. Allowed: null or a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key id> (an IAM statement needs the ARN)."
  }
}

variable "failure_destination" {
  description = "Where failed asynchronous invocations and failed stream batches go: arn is a standard SQS queue (for example integration/dlq arn) or a standard SNS topic. kms_key_arn is the destination's key (null: kms_key_arn); the execution role gets send and key actions on them. Not used for SQS sources, whose dead-letter queue belongs on the source queue."
  type = object({
    arn         = string
    kms_key_arn = optional(string)
  })
  default = null

  validation {
    condition     = var.failure_destination == null ? true : (can(regex(local.arn_patterns.sqs, var.failure_destination.arn)) || can(regex(local.arn_patterns.sns, var.failure_destination.arn))) && !endswith(var.failure_destination.arn, ".fifo")
    error_message = "failure_destination.arn is \"${try(var.failure_destination.arn, "null")}\". Allowed: a standard SQS queue ARN or a standard SNS topic ARN (FIFO destinations are not supported for failure records)."
  }

  validation {
    condition     = var.failure_destination == null ? true : var.failure_destination.kms_key_arn == null ? true : can(regex(local.arn_patterns.kms_key, var.failure_destination.kms_key_arn))
    error_message = "failure_destination.kms_key_arn is \"${try(coalesce(var.failure_destination.kms_key_arn, "null"), "null")}\". Allowed: null or a KMS key ARN arn:<partition>:kms:<region>:<account>:key/<key id>."
  }

  validation {
    condition     = var.failure_destination == null ? true : !contains([for source in values(var.event_sources) : source.arn], var.failure_destination.arn)
    error_message = "failure_destination.arn \"${try(var.failure_destination.arn, "null")}\" is also an event source of this function. Allowed: a destination that does not trigger the function (a loop otherwise)."
  }
}

variable "async_invoke" {
  description = "Asynchronous invocation settings: maximum_event_age_in_seconds (21600, 60 to 21600), maximum_retry_attempts (2, 0 to 2) and on_success_arn (null, or a standard SQS queue, standard SNS topic, Lambda function or EventBridge event bus ARN). Applied to the unqualified function and to the alias."
  type = object({
    maximum_event_age_in_seconds = optional(number, 21600)
    maximum_retry_attempts       = optional(number, 2)
    on_success_arn               = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = floor(var.async_invoke.maximum_event_age_in_seconds) == var.async_invoke.maximum_event_age_in_seconds && var.async_invoke.maximum_event_age_in_seconds >= 60 && var.async_invoke.maximum_event_age_in_seconds <= 21600 && floor(var.async_invoke.maximum_retry_attempts) == var.async_invoke.maximum_retry_attempts && var.async_invoke.maximum_retry_attempts >= 0 && var.async_invoke.maximum_retry_attempts <= 2
    error_message = "async_invoke has maximum_event_age_in_seconds = ${var.async_invoke.maximum_event_age_in_seconds} and maximum_retry_attempts = ${var.async_invoke.maximum_retry_attempts}. Allowed: maximum_event_age_in_seconds a whole number from 60 to 21600; maximum_retry_attempts 0, 1 or 2."
  }

  validation {
    condition = var.async_invoke.on_success_arn == null ? true : (
      ((can(regex(local.arn_patterns.sqs, var.async_invoke.on_success_arn)) || can(regex(local.arn_patterns.sns, var.async_invoke.on_success_arn))) && !endswith(var.async_invoke.on_success_arn, ".fifo")) ||
      can(regex(local.arn_patterns.lambda_function, var.async_invoke.on_success_arn)) ||
      can(regex(local.arn_patterns.event_bus, var.async_invoke.on_success_arn))
    )
    error_message = "async_invoke.on_success_arn is \"${coalesce(var.async_invoke.on_success_arn, "null")}\". Allowed: a standard SQS queue, standard SNS topic, Lambda function or EventBridge event bus ARN (S3 buckets are failure-only destinations)."
  }

  validation {
    condition     = var.async_invoke.on_success_arn == null ? true : !contains([for source in values(var.event_sources) : source.arn], var.async_invoke.on_success_arn)
    error_message = "async_invoke.on_success_arn \"${coalesce(var.async_invoke.on_success_arn, "null")}\" is also an event source of this function. Allowed: a destination that does not trigger the function (a loop otherwise)."
  }
}

variable "invokers" {
  description = "Resource-based invoke permissions keyed by a stable statement ID (^[a-z][a-z0-9]{0,31}$). principal: an AWS service principal (<service>.amazonaws.com), a 12-digit account ID or an IAM role ARN; * is rejected. A service principal needs source_arn or source_account (confused-deputy protection); s3.amazonaws.com and ses.amazonaws.com need source_account. Each entry allows lambda:InvokeFunction on the alias when it exists, else on the function."
  type = map(object({
    principal      = string
    source_arn     = optional(string)
    source_account = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.invokers) : can(regex("^[a-z][a-z0-9]{0,31}$", key))])
    error_message = "invokers keys ${jsonencode([for key in keys(var.invokers) : key if !can(regex("^[a-z][a-z0-9]{0,31}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9]{0,31}$ (the key is the policy statement ID)."
  }

  validation {
    condition     = alltrue([for invoker in values(var.invokers) : can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", invoker.principal)) || can(regex("^[0-9]{12}$", invoker.principal)) || can(regex(local.arn_patterns.iam_role, invoker.principal))])
    error_message = "invokers ${jsonencode({ for key, invoker in var.invokers : key => invoker.principal if !(can(regex("^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.amazonaws\\.com(\\.cn)?$", invoker.principal)) || can(regex("^[0-9]{12}$", invoker.principal)) || can(regex(local.arn_patterns.iam_role, invoker.principal))) })} have an unsupported principal. Allowed: an AWS service principal <service>.amazonaws.com, a 12-digit account ID or an IAM role ARN; * is never accepted."
  }

  validation {
    condition = alltrue([
      for invoker in values(var.invokers) : !can(regex("\\.amazonaws\\.com(\\.cn)?$", invoker.principal)) ? true : (
        (invoker.source_arn != null || invoker.source_account != null) &&
        (!contains(["s3.amazonaws.com", "ses.amazonaws.com"], invoker.principal) || invoker.source_account != null)
      )
    ])
    error_message = "invokers ${jsonencode([for key, invoker in var.invokers : key if can(regex("\\.amazonaws\\.com(\\.cn)?$", invoker.principal)) && !((invoker.source_arn != null || invoker.source_account != null) && (!contains(["s3.amazonaws.com", "ses.amazonaws.com"], invoker.principal) || invoker.source_account != null))])} lack a confused-deputy condition. Allowed: a service principal with source_arn or source_account; s3.amazonaws.com and ses.amazonaws.com always with source_account."
  }

  validation {
    condition     = alltrue([for invoker in values(var.invokers) : (invoker.source_arn == null || can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", coalesce(invoker.source_arn, "none")))) && (invoker.source_account == null || can(regex("^[0-9]{12}$", coalesce(invoker.source_account, "none"))))])
    error_message = "invokers ${jsonencode({ for key, invoker in var.invokers : key => { source_arn = invoker.source_arn, source_account = invoker.source_account } if !((invoker.source_arn == null || can(regex("^arn:aws[a-z-]*:[a-z0-9-]+:[a-z0-9-]*:[0-9]*:.+$", coalesce(invoker.source_arn, "none")))) && (invoker.source_account == null || can(regex("^[0-9]{12}$", coalesce(invoker.source_account, "none"))))) })} have an invalid source. Allowed: source_arn an ARN arn:<partition>:<service>:<region>:<account>:<resource>; source_account a 12-digit account ID."
  }
}

variable "alias" {
  description = "Alias that points at the latest published version. create (true), name (live; 1 to 128 of letters, digits, _ and -, not all digits), description, additional_version_weights (at most one version number to a weight from 0.0 to 1.0, for weighted rollout). With an alias, event source mappings, invoke permissions, the function URL and provisioned concurrency target the alias."
  type = object({
    create                     = optional(bool, true)
    name                       = optional(string, "live")
    description                = optional(string)
    additional_version_weights = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,128}$", var.alias.name)) && !can(regex("^[0-9]+$", var.alias.name))
    error_message = "alias.name is \"${var.alias.name}\". Allowed: 1 to 128 letters, digits, _ or -, not all digits (a number names a version)."
  }

  validation {
    condition     = length(var.alias.additional_version_weights) <= 1 && alltrue([for version, weight in var.alias.additional_version_weights : can(regex("^[0-9]+$", version)) && weight >= 0 && weight <= 1])
    error_message = "alias.additional_version_weights is ${jsonencode(var.alias.additional_version_weights)}. Allowed: at most one entry; the key a version number, the value a weight from 0.0 to 1.0."
  }
}

variable "provisioned_concurrency" {
  description = "Provisioned concurrency on the alias: executions (null = none), a whole number of at least 1 and at most function.reserved_concurrent_executions when that is 0 or more. Needs alias.create = true (AWS does not allow it on $LATEST)."
  type = object({
    executions = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition = var.provisioned_concurrency.executions == null ? true : (
      var.alias.create &&
      floor(var.provisioned_concurrency.executions) == var.provisioned_concurrency.executions &&
      var.provisioned_concurrency.executions >= 1 &&
      (var.function.reserved_concurrent_executions < 0 || var.provisioned_concurrency.executions <= var.function.reserved_concurrent_executions)
    )
    error_message = "provisioned_concurrency.executions is ${coalesce(var.provisioned_concurrency.executions, "null")} with alias.create = ${var.alias.create} and function.reserved_concurrent_executions = ${var.function.reserved_concurrent_executions}. Allowed: a whole number of at least 1, only with alias.create = true, and at most reserved_concurrent_executions when that is 0 or more."
  }

  validation {
    condition     = var.provisioned_concurrency.executions == null || !var.function.snap_start
    error_message = "provisioned_concurrency.executions is ${coalesce(var.provisioned_concurrency.executions, "null")} with function.snap_start = true. Allowed: SnapStart or provisioned concurrency, not both (Lambda SnapStart supported features)."
  }
}

variable "function_url" {
  description = "HTTPS function URL, off by default. create (false); authorization_type AWS_IAM (default) or NONE (explicit public opt-in: anyone can invoke); invoke_mode BUFFERED or RESPONSE_STREAM; invoker_arns (AWS_IAM only): 12-digit account IDs or IAM role ARNs that get lambda:InvokeFunctionUrl and lambda:InvokeFunction through the URL; cors (null or allow_origins plus optional fields)."
  type = object({
    create             = optional(bool, false)
    authorization_type = optional(string, "AWS_IAM")
    invoke_mode        = optional(string, "BUFFERED")
    invoker_arns       = optional(list(string), [])
    cors = optional(object({
      allow_credentials = optional(bool, false)
      allow_headers     = optional(list(string), [])
      allow_methods     = optional(list(string), [])
      allow_origins     = list(string)
      expose_headers    = optional(list(string), [])
      max_age           = optional(number, 0)
    }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["AWS_IAM", "NONE"], var.function_url.authorization_type) && contains(["BUFFERED", "RESPONSE_STREAM"], var.function_url.invoke_mode)
    error_message = "function_url has authorization_type = ${var.function_url.authorization_type} and invoke_mode = ${var.function_url.invoke_mode}. Allowed: authorization_type AWS_IAM or NONE; invoke_mode BUFFERED or RESPONSE_STREAM."
  }

  validation {
    condition     = (length(var.function_url.invoker_arns) == 0 || var.function_url.authorization_type == "AWS_IAM") && alltrue([for principal in var.function_url.invoker_arns : can(regex("^[0-9]{12}$", principal)) || can(regex(local.arn_patterns.iam_role, principal))])
    error_message = "function_url.invoker_arns is ${jsonencode(var.function_url.invoker_arns)} with authorization_type = ${var.function_url.authorization_type}. Allowed: 12-digit account IDs or IAM role ARNs, only with AWS_IAM (NONE is already public)."
  }

  validation {
    condition = var.function_url.cors == null ? true : (
      length(var.function_url.cors.allow_headers) <= 100 &&
      length(var.function_url.cors.expose_headers) <= 100 &&
      length(var.function_url.cors.allow_methods) <= 6 && alltrue([for method in var.function_url.cors.allow_methods : length(method) >= 1 && length(method) <= 6]) &&
      length(var.function_url.cors.allow_origins) >= 1 && length(var.function_url.cors.allow_origins) <= 100 && alltrue([for origin in var.function_url.cors.allow_origins : length(origin) >= 1 && length(origin) <= 253]) &&
      floor(var.function_url.cors.max_age) == var.function_url.cors.max_age && var.function_url.cors.max_age >= 0 && var.function_url.cors.max_age <= 86400
    )
    error_message = "function_url.cors is ${jsonencode(var.function_url.cors)}. Allowed: allow_headers and expose_headers at most 100 each; allow_methods at most 6, each 1 to 6 characters; allow_origins 1 to 100, each 1 to 253 characters; max_age a whole number from 0 to 86400."
  }
}

variable "capacity_provider" {
  description = "Run on Lambda Managed Instances through an existing capacity provider (referenced by ARN, never created). execution_environment_memory_gib_per_vcpu and per_execution_environment_max_concurrency are passed through (null = AWS default); scaling (null or min and max execution environments) creates a function scaling config on $LATEST.PUBLISHED. Cannot be combined with network (the capacity provider owns the VPC)."
  type = object({
    arn                                       = string
    execution_environment_memory_gib_per_vcpu = optional(number)
    per_execution_environment_max_concurrency = optional(number)
    scaling = optional(object({
      min_execution_environments = number
      max_execution_environments = number
    }))
  })
  default = null

  validation {
    condition     = var.capacity_provider == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:capacity-provider:[A-Za-z0-9_-]{1,140}$", var.capacity_provider.arn))
    error_message = "capacity_provider.arn is \"${try(var.capacity_provider.arn, "null")}\". Allowed: a Lambda capacity provider ARN arn:<partition>:lambda:<region>:<account>:capacity-provider:<name> (shape inferred from the AWS Lambda Managed Instances security page)."
  }

  validation {
    condition     = var.capacity_provider == null ? true : var.capacity_provider.scaling == null ? true : floor(var.capacity_provider.scaling.min_execution_environments) == var.capacity_provider.scaling.min_execution_environments && floor(var.capacity_provider.scaling.max_execution_environments) == var.capacity_provider.scaling.max_execution_environments && var.capacity_provider.scaling.min_execution_environments >= 0 && var.capacity_provider.scaling.min_execution_environments <= var.capacity_provider.scaling.max_execution_environments
    error_message = "capacity_provider.scaling is ${try(jsonencode(var.capacity_provider.scaling), "null")}. Allowed: whole numbers with 0 <= min_execution_environments <= max_execution_environments."
  }

  validation {
    condition     = var.capacity_provider == null || var.network == null
    error_message = "capacity_provider and network are both set. Allowed: one of them; a function on a capacity provider uses the capacity provider's VPC configuration."
  }
}

variable "code_signing_config_arn" {
  description = "Optional ARN of an existing code signing configuration (referenced, never created). Zip packages only."
  type        = string
  default     = null

  validation {
    condition     = var.code_signing_config_arn == null ? true : can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:code-signing-config:csc-[a-z0-9]{17}$", var.code_signing_config_arn))
    error_message = "code_signing_config_arn is \"${coalesce(var.code_signing_config_arn, "null")}\". Allowed: null or arn:<partition>:lambda:<region>:<account>:code-signing-config:csc-<17 lowercase letters or digits>."
  }

  validation {
    condition     = var.code_signing_config_arn == null || var.package.image_uri == null
    error_message = "code_signing_config_arn is set for an Image package (${coalesce(var.package.image_uri, "null")}). Allowed: code signing only for Zip packages (filename or s3_bucket)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: errors, throttles, duration, async_events_dropped, destination_delivery_failures, recursive_invocations_dropped, iterator_age, concurrent_executions (see the README for when each exists and its default threshold)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default = {}

  validation {
    condition     = length(setsubtract(var.alarms.disabled, local.alarm_keys)) == 0 && length(setsubtract(keys(var.alarms.thresholds), local.alarm_keys)) == 0
    error_message = "alarms has unknown keys: disabled ${jsonencode(setsubtract(var.alarms.disabled, local.alarm_keys))}, thresholds ${jsonencode(setsubtract(keys(var.alarms.thresholds), local.alarm_keys))}. Allowed keys: ${join(", ", local.alarm_keys)}."
  }
}
