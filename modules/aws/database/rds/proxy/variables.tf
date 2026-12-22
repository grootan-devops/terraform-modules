variable "application" {
  description = "Application label: first part of the proxy name <application>-<environment>-<name> and the Application tag. Lowercase letters, digits and single hyphens; starts with a letter; no trailing hyphen."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.application))
    error_message = "application is \"${var.application}\". Allowed: ^[a-z][a-z0-9]*(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens, starting with a letter, no trailing hyphen; RDS proxy names are lowercase)."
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
  description = "Component name: last part of the proxy name <application>-<environment>-<name>. Lowercase letters, digits and single hyphens; no leading or trailing hyphen. The rendered proxy name is at most 63 characters."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", var.name))
    error_message = "name is \"${var.name}\". Allowed: ^[a-z0-9]+(-[a-z0-9]+)*$ (lowercase letters, digits and single hyphens, no leading or trailing hyphen)."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 63
    error_message = "The proxy name \"${var.application}-${var.environment}-${var.name}\" is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 63 (CreateDBProxy DBProxyName). Shorten application or name."
  }
}

variable "tags" {
  description = "Additional tags for the proxy, its endpoints, the proxy role and the alarms. At most 46 entries. The governance tags Application, Environment, Name and ManagedBy are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }
}

variable "network" {
  description = "Where the proxy runs. subnets: static label (^[a-z][a-z0-9-]{0,31}$) to subnet ID, at least 2, in one VPC and at least two Availability Zones, for example { for i, id in module.vpc.subnet_ids[\"private\"] : \"az$${i}\" => id }. security_group_ids: caller-owned security groups for the proxy and its endpoints, at least 1, unique, not the VPC default group. Changing the subnets replaces the proxy."
  type = object({
    subnets            = map(string)
    security_group_ids = list(string)
  })
  nullable = false

  validation {
    condition     = try(length(var.network.subnets) >= 2, false)
    error_message = "network.subnets has ${try(length(var.network.subnets), 0)} entries. Allowed: at least 2 subnets in different Availability Zones (RDS Proxy network prerequisites)."
  }

  validation {
    condition     = try(alltrue([for label in keys(var.network.subnets) : can(regex("^[a-z][a-z0-9-]{0,31}$", label))]), false)
    error_message = "network.subnets labels must match ^[a-z][a-z0-9-]{0,31}$. Invalid: ${try(join(", ", [for label in keys(var.network.subnets) : label if !can(regex("^[a-z][a-z0-9-]{0,31}$", label))]), "null map")}."
  }

  validation {
    condition     = try(alltrue([for id in values(var.network.subnets) : can(regex("^subnet-[0-9a-f]{8,40}$", id))]), false)
    error_message = "network.subnets values must be subnet IDs (^subnet-[0-9a-f]{8,40}$). Invalid labels: ${try(join(", ", [for label, id in var.network.subnets : label if !can(regex("^subnet-[0-9a-f]{8,40}$", id))]), "null map")}."
  }

  validation {
    condition     = try(length(var.network.security_group_ids) >= 1, false)
    error_message = "network.security_group_ids has ${try(length(var.network.security_group_ids), 0)} entries. Allowed: at least 1 caller-owned security group (the module creates none and never uses the VPC default group)."
  }

  validation {
    condition     = try(alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,40}$", id))]), false)
    error_message = "network.security_group_ids must be security group IDs (^sg-[0-9a-f]{8,40}$). Invalid: ${try(join(", ", [for id in var.network.security_group_ids : coalesce(id, "null") if !can(regex("^sg-[0-9a-f]{8,40}$", id))]), "null list")}."
  }

  validation {
    condition     = try(length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids), false)
    error_message = "network.security_group_ids must not repeat an ID. Got: ${try(join(", ", var.network.security_group_ids), "null list")}."
  }
}

variable "secret_arns" {
  description = "Secrets Manager secrets the proxy uses to log in to the database: static label (^[a-z][a-z0-9_-]{0,31}$) to secret ARN, 1 to 200 entries, unique, in the caller's account, partition and Region. Each secret holds {\"username\": ..., \"password\": ...} and is encrypted with a customer managed symmetric key (not aws/secretsmanager). The proxy role gets secretsmanager:GetSecretValue on exactly these ARNs."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(var.secret_arns) >= 1 && length(var.secret_arns) <= 200
    error_message = "secret_arns has ${length(var.secret_arns)} entries. Allowed: 1 to 200 (CreateDBProxy Auth; the module uses Secrets Manager authentication only)."
  }

  validation {
    condition     = alltrue([for label in keys(var.secret_arns) : can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])
    error_message = "secret_arns labels must match ^[a-z][a-z0-9_-]{0,31}$. Invalid: ${join(", ", [for label in keys(var.secret_arns) : label if !can(regex("^[a-z][a-z0-9_-]{0,31}$", label))])}."
  }

  validation {
    condition     = alltrue([for arn in values(var.secret_arns) : try(can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])
    error_message = "secret_arns values must be Secrets Manager secret ARNs (arn:<partition>:secretsmanager:<region>:<account>:secret:<name>, 20 to 2048 characters). Invalid labels: ${join(", ", [for label, arn in var.secret_arns : label if !try(can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn)) && length(arn) >= 20 && length(arn) <= 2048, false)])}."
  }

  validation {
    condition     = length(distinct(values(var.secret_arns))) == length(var.secret_arns)
    error_message = "secret_arns must not list the same ARN under two labels. Labels sharing an ARN: ${join(", ", [for label, arn in var.secret_arns : label if length([for other in values(var.secret_arns) : other if other == arn]) > 1])}."
  }
}

variable "target" {
  description = "The database the proxy fronts, in the caller's account, partition and Region. type: instance (an RDS for PostgreSQL DB instance) or cluster (an Aurora PostgreSQL or Multi-AZ DB cluster); must be known at plan (a literal). arn: the instance ARN (arn:...:rds:<region>:<account>:db:<id>) or cluster ARN (arn:...:rds:<region>:<account>:cluster:<id>); may be unknown at plan, for example the arn output of a database module in the same apply. The ARN's resource type must match type."
  type = object({
    type = string
    arn  = string
  })
  nullable = false

  validation {
    condition     = contains(["instance", "cluster"], coalesce(var.target.type, "null"))
    error_message = "target.type is \"${coalesce(var.target.type, "null")}\". Allowed: instance, cluster."
  }

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:(db|cluster):[a-z](-?[a-z0-9]+)*$", var.target.arn))
    error_message = "target.arn is \"${coalesce(var.target.arn, "null")}\". Allowed: an RDS DB instance ARN (arn:<partition>:rds:<region>:<account>:db:<id>) or DB cluster ARN (arn:<partition>:rds:<region>:<account>:cluster:<id>) with a lowercase identifier. Proxy, snapshot, alias and other ARNs are rejected."
  }
}

variable "auth" {
  description = "Authentication settings applied to every secret. iam_auth: REQUIRED (clients connect with an IAM token and rds-db:connect on the proxy; default) or DISABLED (clients use the database password). client_password_auth_type: POSTGRES_SCRAM_SHA_256 (default) or POSTGRES_MD5."
  type = object({
    iam_auth                  = optional(string, "REQUIRED")
    client_password_auth_type = optional(string, "POSTGRES_SCRAM_SHA_256")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["REQUIRED", "DISABLED"], coalesce(var.auth.iam_auth, "null"))
    error_message = "auth.iam_auth is \"${coalesce(var.auth.iam_auth, "null")}\". Allowed: REQUIRED, DISABLED (ENABLED is SQL Server only)."
  }

  validation {
    condition     = contains(["POSTGRES_SCRAM_SHA_256", "POSTGRES_MD5"], coalesce(var.auth.client_password_auth_type, "null"))
    error_message = "auth.client_password_auth_type is \"${coalesce(var.auth.client_password_auth_type, "null")}\". Allowed for PostgreSQL: POSTGRES_SCRAM_SHA_256, POSTGRES_MD5."
  }
}

variable "connection" {
  description = "Client timeout and connection pool. idle_client_timeout: seconds, whole number at least 1, default 1800. max_connections_percent: 1 to 100 of the database max_connections, default 100. max_idle_connections_percent: 0 to max_connections_percent; null (default) sends floor(max_connections_percent / 2). connection_borrow_timeout: 0 to 300 seconds, default 120. init_query: null or non-empty SQL run on each new database connection; plain text, never put secrets in it."
  type = object({
    idle_client_timeout          = optional(number, 1800)
    max_connections_percent      = optional(number, 100)
    max_idle_connections_percent = optional(number, null)
    connection_borrow_timeout    = optional(number, 120)
    init_query                   = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = try(floor(var.connection.idle_client_timeout) == var.connection.idle_client_timeout && var.connection.idle_client_timeout >= 1, false)
    error_message = "connection.idle_client_timeout is ${coalesce(var.connection.idle_client_timeout, "null")}. Allowed: a whole number of seconds, at least 1."
  }

  validation {
    condition     = try(floor(var.connection.max_connections_percent) == var.connection.max_connections_percent && var.connection.max_connections_percent >= 1 && var.connection.max_connections_percent <= 100, false)
    error_message = "connection.max_connections_percent is ${coalesce(var.connection.max_connections_percent, "null")}. Allowed: a whole number from 1 to 100."
  }

  validation {
    condition     = try(floor(var.connection.connection_borrow_timeout) == var.connection.connection_borrow_timeout && var.connection.connection_borrow_timeout >= 0 && var.connection.connection_borrow_timeout <= 300, false)
    error_message = "connection.connection_borrow_timeout is ${coalesce(var.connection.connection_borrow_timeout, "null")}. Allowed: a whole number of seconds from 0 to 300 (ConnectionPoolConfiguration)."
  }

  validation {
    condition     = var.connection.max_idle_connections_percent == null ? true : try(floor(var.connection.max_idle_connections_percent) == var.connection.max_idle_connections_percent && var.connection.max_idle_connections_percent >= 0 && var.connection.max_idle_connections_percent <= var.connection.max_connections_percent, false)
    error_message = "connection.max_idle_connections_percent is ${coalesce(var.connection.max_idle_connections_percent, "null")} with max_connections_percent ${coalesce(var.connection.max_connections_percent, "null")}. Allowed: null or a whole number from 0 to max_connections_percent."
  }

  validation {
    condition     = var.connection.init_query == null ? true : length(trimspace(var.connection.init_query)) > 0
    error_message = "connection.init_query is empty. Allowed: null (no query) or a non-empty SQL statement."
  }
}

variable "endpoints" {
  description = "Additional proxy endpoints, only for an aurora-postgresql cluster target (target.type = cluster): key (^[a-z0-9]+(-[a-z0-9]+)*$; the endpoint is named <application>-<environment>-<name>-<key>, at most 63 characters) to { target_role = READ_ONLY (default) or READ_WRITE }. At most 20. Each endpoint uses network.subnets and network.security_group_ids. Empty: none."
  type = map(object({
    target_role = optional(string, "READ_ONLY")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.endpoints) <= 20
    error_message = "endpoints has ${length(var.endpoints)} entries. Allowed: at most 20 per proxy."
  }

  validation {
    condition     = alltrue([for key in keys(var.endpoints) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", key))])
    error_message = "endpoints keys must match ^[a-z0-9]+(-[a-z0-9]+)*$. Invalid: ${join(", ", [for key in keys(var.endpoints) : key if !can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", key))])}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : contains(["READ_WRITE", "READ_ONLY"], coalesce(endpoint.target_role, "null"))])
    error_message = "endpoints target_role must be READ_WRITE or READ_ONLY. Invalid: ${join(", ", [for key, endpoint in var.endpoints : "${key} (${coalesce(endpoint.target_role, "null")})" if !contains(["READ_WRITE", "READ_ONLY"], coalesce(endpoint.target_role, "null"))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.endpoints) : length("${var.application}-${var.environment}-${var.name}-${key}") <= 63])
    error_message = "Endpoint names longer than 63 characters: ${join(", ", [for key in keys(var.endpoints) : "${var.application}-${var.environment}-${var.name}-${key} (${length("${var.application}-${var.environment}-${var.name}-${key}")})" if length("${var.application}-${var.environment}-${var.name}-${key}") > 63])}. Allowed: <application>-<environment>-<name>-<key> of at most 63 characters."
  }

  validation {
    condition     = length(var.endpoints) == 0 || var.target.type == "cluster"
    error_message = "endpoints is set (${join(", ", keys(var.endpoints))}) but target.type is \"${var.target.type}\". Allowed: additional endpoints only with an Aurora PostgreSQL cluster target (CreateDBProxyEndpoint)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: availability, database_connections_setup_failed, client_connections_setup_failed_auth, connection_pool_saturation. thresholds overrides a default by key (at least 0; availability at most 100). sns_topic_arn receives alarm and OK notifications."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["availability", "database_connections_setup_failed", "client_connections_setup_failed_auth", "connection_pool_saturation"], key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(["availability", "database_connections_setup_failed", "client_connections_setup_failed_auth", "connection_pool_saturation"], key)])}. Allowed: availability, database_connections_setup_failed, client_connections_setup_failed_auth, connection_pool_saturation."
  }

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["availability", "database_connections_setup_failed", "client_connections_setup_failed_auth", "connection_pool_saturation"], key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(["availability", "database_connections_setup_failed", "client_connections_setup_failed_auth", "connection_pool_saturation"], key)])}. Allowed: availability, database_connections_setup_failed, client_connections_setup_failed_auth, connection_pool_saturation."
  }

  validation {
    condition     = alltrue([for key, value in var.alarms.thresholds : value >= 0 && (key != "availability" || value <= 100)])
    error_message = "alarms.thresholds out of range: ${join(", ", [for key, value in var.alarms.thresholds : "${key} = ${value}" if !(value >= 0 && (key != "availability" || value <= 100))])}. Allowed: at least 0; availability at most 100 (a percentage)."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn is \"${coalesce(var.alarms.sns_topic_arn, "null")}\". Allowed: null or an SNS topic ARN (arn:<partition>:sns:<region>:<account>:<topic>)."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the proxy role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|aws):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn is \"${coalesce(var.permissions_boundary_arn, "null")}\". Allowed: null or an IAM policy ARN (arn:<partition>:iam::<account or aws>:policy/<path><name>)."
  }
}
