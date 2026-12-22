variable "application" {
  description = "Application name. First part of the namespace and workgroup name <application>-<environment>-<name>, and the Application tag. Lowercase letters, digits and hyphens; must start with a letter."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: lowercase letters, digits and hyphens, starting with a letter (Redshift Serverless name rule)."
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
  description = "Name part. The namespace and the workgroup are both named <application>-<environment>-<name>. Lowercase letters, digits and hyphens; the rendered name is 3 to 64 characters and may not end in a hyphen."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name is \"${var.name}\". Allowed: lowercase letters, digits and hyphens, starting with a letter and ending with a letter or digit."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") >= 3 && length("${var.application}-${var.environment}-${var.name}") <= 64
    error_message = "The rendered name \"${var.application}-${var.environment}-${var.name}\" has ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: 3 to 64."
  }
}

variable "tags" {
  description = "Caller tags merged under the four mandatory tags on the namespace and workgroup. At most 46. Provider default_tags count against the same 50-tag AWS limit."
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
  description = "ARN or key ID of the customer managed KMS key. It encrypts the namespace (data at rest, backups and recovery points) and the Secrets Manager secret that holds the managed admin password. Required. Create the key with security/kms at the root of your stack and pass its arn. Aliases are not accepted."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "admin_username" {
  description = "Admin user name for the namespace. The password is generated and stored by Redshift in Secrets Manager; the module never takes or writes a password."
  type        = string
  default     = "admin_user"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z_][a-z0-9_]{0,126}$", var.admin_username)) && var.admin_username != "rdsdb"
    error_message = "admin_username is \"${var.admin_username}\". Allowed: lowercase letters, digits and underscores, starting with a letter or underscore, at most 127 characters, not rdsdb."
  }
}

variable "db_name" {
  description = "Name of the default database created in the namespace."
  type        = string
  default     = "dev"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{0,62}$", var.db_name))
    error_message = "db_name is \"${var.db_name}\". Allowed: lowercase letters and digits, starting with a letter, at most 63 characters."
  }
}

variable "iam_role_arns" {
  description = "IAM role ARNs the namespace may use for COPY, UNLOAD and federated queries. The caller creates them. Each must trust redshift.amazonaws.com or redshift-serverless.amazonaws.com."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.iam_role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "iam_role_arns contains an invalid role ARN. Allowed: arn:<partition>:iam::<12-digit account>:role/<path and name>."
  }
}

variable "default_iam_role_arn" {
  description = "Default role for COPY and UNLOAD when a statement does not name one. Null, or one of iam_role_arns (checked at plan time in the namespace)."
  type        = string
  default     = null
}

variable "log_exports" {
  description = "Log types exported to CloudWatch Logs: userlog, connectionlog and useractivitylog. Default all three."
  type        = list(string)
  default     = ["userlog", "connectionlog", "useractivitylog"]
  nullable    = false

  validation {
    condition     = alltrue([for log in var.log_exports : contains(["userlog", "connectionlog", "useractivitylog"], log)])
    error_message = "log_exports contains an invalid type. Allowed: userlog, connectionlog and useractivitylog."
  }
}

variable "workgroup" {
  description = "Workgroup compute and network settings. base_capacity in RPUs (default 128; 8 to 512 in steps of 8). max_capacity null (no cap) or at least base_capacity. subnet_ids: at least three subnets in different Availability Zones. security_group_ids optional. port default 5439 (1150 to 65535). enhanced_vpc_routing default true. publicly_accessible default false."
  type = object({
    base_capacity        = optional(number, 128)
    max_capacity         = optional(number)
    subnet_ids           = list(string)
    security_group_ids   = optional(list(string), [])
    port                 = optional(number, 5439)
    enhanced_vpc_routing = optional(bool, true)
    publicly_accessible  = optional(bool, false)
  })
  nullable = false

  validation {
    condition     = var.workgroup.base_capacity >= 8 && var.workgroup.base_capacity <= 512 && floor(var.workgroup.base_capacity) == var.workgroup.base_capacity && var.workgroup.base_capacity % 8 == 0
    error_message = "workgroup.base_capacity is ${var.workgroup.base_capacity}. Allowed: 8 to 512 in steps of 8."
  }

  validation {
    condition     = var.workgroup.max_capacity == null || var.workgroup.max_capacity >= var.workgroup.base_capacity
    error_message = "workgroup.max_capacity is ${coalesce(var.workgroup.max_capacity, 0)} and base_capacity is ${var.workgroup.base_capacity}. Allowed: null, or at least base_capacity."
  }

  validation {
    condition     = length(var.workgroup.subnet_ids) >= 3
    error_message = "workgroup.subnet_ids has ${length(var.workgroup.subnet_ids)} entries. Allowed: at least 3 subnets in different Availability Zones."
  }

  validation {
    condition     = var.workgroup.port >= 1150 && var.workgroup.port <= 65535 && floor(var.workgroup.port) == var.workgroup.port
    error_message = "workgroup.port is ${var.workgroup.port}. Allowed: a whole number from 1150 to 65535."
  }
}
