variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the proxy and its address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change renames the proxy and its address."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change renames the proxy and its address."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "The name <application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "proxy_name" {
  description = "Own name of the proxy, for when <application>-<environment>-<name> is longer than the 63 characters that AWS allows. It is part of the address. A change renames the proxy and its address."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}")) <= 63
    error_message = "The proxy name \"${coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}")}\" has ${length(coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}"))} characters. AWS allows at most 63. Set proxy_name to a shorter name."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The proxy name \"${coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set proxy_name."
  }
}

variable "tags" {
  description = "Additional tags of the proxy, its endpoints, the role, the log group, the alarms and the alerts. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries, because AWS allows 50 and the module adds 4. Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags must not use keys that start with aws:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "engine" {
  description = "The same word as for the database. RDS instance: mysql, mariadb, postgres, or sqlserver, also with its edition (sqlserver-ee, -se, -ex, -web), not the Developer Editions. Aurora cluster: aurora-mysql or aurora-postgresql. The proxy listens on 3306 for MySQL and MariaDB, 5432 for PostgreSQL and 1433 for SQL Server. A change between these three groups makes a new proxy."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["mysql", "mariadb", "postgres", "aurora-mysql", "aurora-postgresql", "sqlserver", "sqlserver-ee", "sqlserver-ex", "sqlserver-se", "sqlserver-web"], var.engine)
    error_message = "engine must be mysql, mariadb, postgres, aurora-mysql, aurora-postgresql, or sqlserver, also with -ee, -se, -ex or -web. AWS has no RDS Proxy for Oracle, Db2 and RDS Custom, and it is not confirmed for the Developer Editions of SQL Server. Got \"${var.engine}\"."
  }
}

variable "target" {
  description = "The database behind the proxy, in the same account, Region and VPC. type: instance (one RDS instance, not a read replica) or cluster (an Aurora cluster). id: its identifier, such as module.database.id. resource_id: its ID that starts with db- or cluster-, needed with iam_users, not allowed with an own role. A change registers the other database in the same proxy."
  type = object({
    type        = string
    id          = string
    resource_id = optional(string, null)
  })
  nullable = false

  validation {
    condition     = try(contains(["instance", "cluster"], var.target.type), false)
    error_message = "target.type must be instance or cluster. Got \"${try(coalesce(var.target.type, "null"), "null")}\"."
  }

  validation {
    condition     = (try(var.target.type, "") == "cluster") == startswith(var.engine, "aurora-")
    error_message = "target.type must be cluster with engine aurora-mysql and aurora-postgresql, and instance with every other engine. Got type \"${try(coalesce(var.target.type, "null"), "null")}\" and engine \"${var.engine}\"."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.target.id)) && try(length(var.target.id) <= 63, false)
    error_message = "target.id must be the identifier of the instance or cluster, such as shop-prod-orders: not an ARN, not an address and not the ID that starts with db- and capital letters. Got \"${try(coalesce(var.target.id, "null"), "null")}\"."
  }

  validation {
    condition     = var.target.resource_id == null || can(regex(var.target.type == "cluster" ? "^cluster-[A-Z0-9]+$" : "^db-[A-Z0-9]+$", var.target.resource_id))
    error_message = "target.resource_id must start with ${try(var.target.type == "cluster" ? "cluster-" : "db-", "db- or cluster-")}, followed by capital letters and digits. Got \"${try(coalesce(var.target.resource_id, "null"), "null")}\"."
  }

  validation {
    condition     = var.role != null ? var.target.resource_id == null : (length(var.iam_users) > 0) == (var.target.resource_id != null)
    error_message = "target.resource_id is needed exactly when iam_users has names, because the role of the module names the database with it. Leave it out with an own role. Got ${length(var.iam_users)} iam_users, ${var.role == null ? "no role" : "a role"} and resource_id \"${try(coalesce(var.target.resource_id, "null"), "null")}\"."
  }
}

variable "iam_users" {
  description = "Database users that log in with IAM all the way, without a password: from the app to the proxy, and from the proxy to the database. The database needs IAM login turned on, and each user must be made for it. Not for SQL Server. At least one user in iam_users or secrets."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.iam_users) == 0 || !startswith(var.engine, "sqlserver")
    error_message = "iam_users does not work with SQL Server: AWS lets the proxy log in there only with a password. Use secrets, with iam_login = true apps still log in to the proxy with IAM."
  }

  validation {
    condition     = alltrue([for user in var.iam_users : can(regex("^[A-Za-z_][A-Za-z0-9_.@$-]{0,127}$", user)) && user != "rdsproxyadmin"])
    error_message = "iam_users must be names of database users: 1 to 128 letters, digits and _ . @ $ -, without *, and not rdsproxyadmin, which belongs to AWS. Got ${join(", ", var.iam_users)}."
  }
}

variable "secrets" {
  description = "Database users with a password, by the name of the user. arn: the secret with the keys username and password, in the same Region. kms_key_arn: the KMS key of the secret, if it has one of yours. iam_login: true (default) lets apps log in to the proxy with IAM only, false with the password only. The module never reads the secret. At most 200."
  type = map(object({
    arn         = string
    kms_key_arn = optional(string, null)
    iam_login   = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.secrets) + length(var.iam_users) > 0 && length(var.secrets) <= 200
    error_message = "Name at least one database user in secrets or iam_users, and at most 200 in secrets. Got ${length(var.secrets)} secrets and ${length(var.iam_users)} iam_users."
  }

  validation {
    condition     = alltrue([for user in keys(var.secrets) : can(regex("^[A-Za-z_][A-Za-z0-9_.@$-]{0,127}$", user)) && user != "rdsproxyadmin"])
    error_message = "The keys of secrets must be names of database users: 1 to 128 letters, digits and _ . @ $ -, and not rdsproxyadmin, which belongs to AWS. Got ${join(", ", keys(var.secrets))}."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : try(can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@!-]+$", secret.arn)), false)])
    error_message = "secrets[*].arn must be the full ARN of a secret in Secrets Manager. Got ${jsonencode({ for user, secret in var.secrets : user => try(secret.arn, null) })}."
  }

  validation {
    condition     = alltrue([for secret in values(var.secrets) : try(secret.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", secret.kms_key_arn))])
    error_message = "secrets[*].kms_key_arn must be the ARN of a KMS key, not an alias. Got ${jsonencode({ for user, secret in var.secrets : user => try(secret.kms_key_arn, null) })}."
  }

  validation {
    condition     = length(distinct([for secret in values(var.secrets) : try(secret.arn, null)])) == length(var.secrets)
    error_message = "secrets must not name a secret twice: a secret holds one user. Got ${join(", ", [for secret in values(var.secrets) : try(secret.arn, "null")])}."
  }

  validation {
    condition     = length(setintersection(var.iam_users, keys(var.secrets))) == 0
    error_message = "A user is either in iam_users or in secrets. In both: ${join(", ", setintersection(var.iam_users, keys(var.secrets)))}."
  }
}

variable "role" {
  description = "Your own role for the proxy, as { arn }. It must trust rds.amazonaws.com and may read the secrets, or log in to the database. By default the module makes one with only these rights."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(coalesce(var.role.arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.role == null || length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "managed_policy_arns and permissions_boundary_arn belong to the role of the module. Leave them out together with role."
  }
}

variable "managed_policy_arns" {
  description = "More policies for the role of the module, as ARNs."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(var.managed_policy_arns)}."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of a policy that limits what the role of the module can do."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "subnet_ids" {
  description = "Private subnets for the proxy, in the VPC of the database and in at least two zones. They need at least 10 free addresses, and more for a larger database. A change makes a new proxy."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) >= 2 && length(distinct(var.subnet_ids)) == length(var.subnet_ids) && alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids needs at least two different subnet IDs, in different zones. Got ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the proxy, 1 to 5. In: the port of the proxy (output port) from the apps. Out: the port of the database, to the group of the database. The module opens nothing itself."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(var.security_group_ids) <= 5 && length(distinct(var.security_group_ids)) == length(var.security_group_ids) && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs 1 to 5 different security group IDs. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "network_type" {
  description = "IP versions. endpoint, for the apps: ipv4 (default), ipv6 or dual. database, from the proxy to the database: ipv4 (default) or ipv6. ipv6 for the apps needs ipv6 for the database. The subnets and the database must support it. A change makes a new proxy."
  type = object({
    endpoint = optional(string, "ipv4")
    database = optional(string, "ipv4")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["ipv4", "ipv6", "dual"], var.network_type.endpoint) && contains(["ipv4", "ipv6"], var.network_type.database)
    error_message = "network_type.endpoint must be ipv4, ipv6 or dual, and network_type.database ipv4 or ipv6. Got ${jsonencode(var.network_type)}."
  }

  validation {
    condition     = var.network_type.endpoint != "ipv6" || var.network_type.database == "ipv6"
    error_message = "network_type.endpoint ipv6 needs network_type.database ipv6. Got ${jsonencode(var.network_type)}."
  }
}

variable "endpoints" {
  description = "More addresses for an Aurora cluster, by your own label, at most 20. role: read_only (default, spreads the clients over the readers) or read_write. subnet_ids and security_group_ids: of another VPC in the same Region, both or none; by default those of the proxy. Each one costs money while it exists. A change of role or subnet_ids makes a new one."
  type = map(object({
    role               = optional(string, "read_only")
    subnet_ids         = optional(list(string), null)
    security_group_ids = optional(list(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.endpoints) == 0 || try(var.target.type == "cluster", false)
    error_message = "endpoints works only with an Aurora cluster (target.type = cluster). AWS has no more endpoints for an RDS instance."
  }

  validation {
    condition     = length(var.endpoints) <= 20 && alltrue([for label, endpoint in var.endpoints : endpoint != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length("${coalesce(var.proxy_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 63])
    error_message = "endpoints takes at most 20 entries, not null. Labels have lowercase letters, digits and single -, and <proxy name>-<label> is at most 63 characters. Got ${join(", ", keys(var.endpoints))}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(contains(["read_only", "read_write"], endpoint.role), false)])
    error_message = "endpoints[*].role must be read_only or read_write. Got ${jsonencode({ for label, endpoint in var.endpoints : label => try(endpoint.role, null) })}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try((endpoint.subnet_ids == null) == (endpoint.security_group_ids == null), true)])
    error_message = "endpoints[*] needs both subnet_ids and security_group_ids, or none: a security group works only in its own VPC."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(endpoint.subnet_ids, null) == null ? true : length(endpoint.subnet_ids) >= 2 && length(distinct(endpoint.subnet_ids)) == length(endpoint.subnet_ids) && alltrue([for subnet in endpoint.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])])
    error_message = "endpoints[*].subnet_ids needs at least two different subnet IDs, in different zones. Got ${jsonencode({ for label, endpoint in var.endpoints : label => try(endpoint.subnet_ids, null) })}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(endpoint.security_group_ids, null) == null ? true : length(endpoint.security_group_ids) >= 1 && length(endpoint.security_group_ids) <= 5 && length(distinct(endpoint.security_group_ids)) == length(endpoint.security_group_ids) && alltrue([for group in endpoint.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])])
    error_message = "endpoints[*].security_group_ids needs 1 to 5 different security group IDs. Got ${jsonencode({ for label, endpoint in var.endpoints : label => try(endpoint.security_group_ids, null) })}."
  }
}

variable "pool" {
  description = "Connections from the proxy to the database. max_connections_percent: share of max_connections that the proxy may use, 1 to 100, by default 100, and 10 for SQL Server as in AWS. max_idle_connections_percent: how many of them may stay open without work, by default half. borrow_timeout_seconds: how long a query waits for a free connection, 0 to 300, default 120. init_query: SQL for each new connection, such as SET time_zone; readable for everybody who may look at the proxy, so never a password. ignore_set_statements: only MySQL and MariaDB, shares a connection although a client used SET."
  type = object({
    max_connections_percent      = optional(number, null)
    max_idle_connections_percent = optional(number, null)
    borrow_timeout_seconds       = optional(number, 120)
    init_query                   = optional(string, null)
    ignore_set_statements        = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.pool.max_connections_percent == null ? true : var.pool.max_connections_percent >= 1 && var.pool.max_connections_percent <= 100 && floor(var.pool.max_connections_percent) == var.pool.max_connections_percent
    error_message = "pool.max_connections_percent must be a whole number from 1 to 100. Got ${coalesce(var.pool.max_connections_percent, "null")}."
  }

  validation {
    condition     = var.pool.max_idle_connections_percent == null ? true : var.pool.max_idle_connections_percent >= 0 && var.pool.max_idle_connections_percent <= coalesce(var.pool.max_connections_percent, startswith(var.engine, "sqlserver") ? 10 : 100) && floor(var.pool.max_idle_connections_percent) == var.pool.max_idle_connections_percent
    error_message = "pool.max_idle_connections_percent must be a whole number from 0 to max_connections_percent (${coalesce(var.pool.max_connections_percent, startswith(var.engine, "sqlserver") ? 10 : 100)}). Got ${coalesce(var.pool.max_idle_connections_percent, "null")}."
  }

  validation {
    condition     = var.pool.borrow_timeout_seconds >= 0 && var.pool.borrow_timeout_seconds <= 300 && floor(var.pool.borrow_timeout_seconds) == var.pool.borrow_timeout_seconds
    error_message = "pool.borrow_timeout_seconds must be a whole number from 0 to 300. Got ${var.pool.borrow_timeout_seconds}."
  }

  validation {
    condition     = var.pool.init_query == null ? true : length(trimspace(var.pool.init_query)) > 0
    error_message = "pool.init_query must not be empty. Leave it out for no query."
  }

  validation {
    condition     = !var.pool.ignore_set_statements || local.engine.family == "MYSQL"
    error_message = "pool.ignore_set_statements works only with MySQL and MariaDB. AWS has no such setting for PostgreSQL and SQL Server."
  }
}

variable "idle_client_timeout_seconds" {
  description = "The proxy closes a client that sends nothing for this long, 60 to 28800 seconds. Default 1800. After 24 hours it closes every client connection."
  type        = number
  default     = 1800
  nullable    = false

  validation {
    condition     = var.idle_client_timeout_seconds >= 60 && var.idle_client_timeout_seconds <= 28800 && floor(var.idle_client_timeout_seconds) == var.idle_client_timeout_seconds
    error_message = "idle_client_timeout_seconds must be a whole number from 60 to 28800 (8 hours). Got ${var.idle_client_timeout_seconds}."
  }
}

variable "logs" {
  description = "Log group /aws/rds/proxy/<proxy name>. The proxy always writes a log, and AWS would keep it forever and without your key. So the module always makes the group first, and keeps the logs for retention_days, 3 by default."
  type = object({
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be a number of days that CloudWatch Logs knows: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_days}."
  }
}

variable "encryption" {
  description = "Encryption of the log group: customer_key uses kms_key_arn, aws_key uses the key that AWS owns. The proxy itself stores no data. AWS always encrypts logs, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key for the log group, in the same account and Region. Needed with customer_key, not allowed with aws_key. Its policy must allow CloudWatch Logs."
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

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. borrow_latency, client_connections and pinned exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["availability", "borrow_latency", "client_connections", "connect_failures", "connections", "login_failures", "pinned"])) == 0
    error_message = "alarms.disabled and thresholds take availability, borrow_latency, client_connections, connect_failures, connections, login_failures and pinned. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["availability", "connections", "pinned"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for availability, connections and pinned, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about the proxy to an SNS topic, by your own label, off by default. events: no_addresses (the subnets are full), throttled (too many new clients), target_removed (the database is gone), deleted and changed; default all but changed. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["deleted", "no_addresses", "target_removed", "throttled"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-rds-proxy-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-rds-proxy-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["changed", "deleted", "no_addresses", "target_removed", "throttled"])) == 0, false)])
    error_message = "alerts[*].events takes no_addresses, throttled, target_removed, deleted and changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
