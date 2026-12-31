variable "type" {
  description = "serverless (default): you pay only while queries run. cluster: nodes that you choose, paid by hour. Cannot change for a running warehouse."
  type        = string
  default     = "serverless"
  nullable    = false

  validation {
    condition     = contains(["serverless", "cluster"], var.type)
    error_message = "type must be serverless or cluster. Got \"${var.type}\"."
  }
}

variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running warehouse."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Cannot change for a running warehouse."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running warehouse."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 200
    error_message = "<application>-<environment>-<name> must be at most 200 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "warehouse_name" {
  description = "Own name of the warehouse, for when <application>-<environment>-<name> is longer than 63 characters. Cannot change for a running warehouse."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.warehouse_name, local.rendered_name))) && length(coalesce(var.warehouse_name, local.rendered_name)) <= 63
    error_message = "The name \"${coalesce(var.warehouse_name, local.rendered_name)}\" must start with a lowercase letter, have only lowercase letters, digits and single -, not at the end, and at most 63 characters. Set warehouse_name."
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
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags must not use keys that start with aws:. Got ${join(", ", keys(var.tags))}."
  }
}

variable "serverless" {
  description = "Only for type serverless. Compute in RPU, one is 16 GB of memory: base_capacity is where each query starts: left out it is 4, the smallest, in the Regions where AWS offers 4, and 8 in all others. You can set 4 (few Regions, up to 32 TB of data), 8 to 512 in steps of 8, or up to 1024 in steps of 32. max_capacity is the most that AWS adds under load (32). price_performance lets AWS choose the size in place of base_capacity: 1 is the cheapest, 25, 50, 75, and 100 the fastest. custom_domain is an own host name: name, and certificate_arn of its certificate in this Region; make a CNAME record from it to endpoint."
  type = object({
    base_capacity     = optional(number, null)
    max_capacity      = optional(number, 32)
    price_performance = optional(number, null)
    custom_domain = optional(object({
      name            = string
      certificate_arn = string
    }), null)
  })
  default = null

  validation {
    condition     = var.serverless == null || var.type == "serverless"
    error_message = "serverless is only for type serverless. Got type \"${var.type}\": use the input cluster."
  }

  validation {
    condition     = var.serverless == null ? true : contains(concat([4], range(8, 513, 8), range(544, 1025, 32)), coalesce(var.serverless.base_capacity, 8))
    error_message = "serverless.base_capacity must be 4, 8 to 512 in steps of 8, or 544 to 1024 in steps of 32. Got ${try(coalesce(var.serverless.base_capacity, "left out"), "null")}."
  }

  validation {
    condition     = var.serverless == null ? true : var.serverless.max_capacity >= (var.serverless.price_performance == null ? coalesce(var.serverless.base_capacity, 4) : 8) && var.serverless.max_capacity <= 5632 && floor(var.serverless.max_capacity / 8) * 8 == var.serverless.max_capacity
    error_message = "serverless.max_capacity must be from base_capacity to 5632, in steps of 8. Got ${try(var.serverless.max_capacity, "null")} with base_capacity ${try(coalesce(var.serverless.base_capacity, "left out"), "null")}."
  }

  validation {
    condition     = var.serverless == null ? true : var.serverless.price_performance == null ? true : contains([1, 25, 50, 75, 100], var.serverless.price_performance)
    error_message = "serverless.price_performance must be null, 1, 25, 50, 75 or 100."
  }

  validation {
    condition     = var.serverless == null ? true : var.serverless.custom_domain == null ? true : can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?[.])+[a-z]{2,}$", var.serverless.custom_domain.name)) && can(regex("^arn:aws[a-z-]*:acm:[a-z0-9-]+:[0-9]{12}:certificate/.+$", var.serverless.custom_domain.certificate_arn))
    error_message = "serverless.custom_domain needs a host name such as warehouse.example.com, and the ARN of a certificate in ACM."
  }
}

variable "cluster" {
  description = "Only for type cluster. node_type (rg.large) and nodes (1) are the size; you pay for each node and hour. multi_az (false): nodes in two zones at the same time, twice the price. change_zone (true): AWS may move the cluster to another zone. schedules, by label, pause and resume it by the clock in UTC, not with multi_az: action, schedule such as cron(0 20 ? * MON-FRI *), enabled, and start_time and end_time such as 2027-01-31T00:00:00Z, between which it counts. schedule_role: managed_policy_arns and permissions_boundary_arn of the role for that. endpoint_accounts, by label: account_id and vpc_ids (all) that may make a private entrance. maintenance_window such as sun:03:00-sun:04:00. backup_retention_days (7) of automatic snapshots, manual_snapshot_days (-1, for ever) of new snapshots that somebody makes by hand outside of this module, backup_schedule such as [\"rate(12 hours)\"], backup_copy to another Region: region, kms_key_arn there, retention_days (7), and manual_snapshot_days there for the copies of snapshots made by hand (for ever when left out). final_snapshot (true) makes <warehouse>-final on delete. restore makes a new cluster from a snapshot: snapshot_id or snapshot_arn, cluster, owner_account."
  type = object({
    node_type   = optional(string, "rg.large")
    nodes       = optional(number, 1)
    multi_az    = optional(bool, false)
    change_zone = optional(bool, true)
    schedules = optional(map(object({
      action     = string
      schedule   = string
      enabled    = optional(bool, true)
      start_time = optional(string, null)
      end_time   = optional(string, null)
    })), {})
    schedule_role = optional(object({
      managed_policy_arns      = optional(list(string), [])
      permissions_boundary_arn = optional(string, null)
    }), {})
    endpoint_accounts = optional(map(object({
      account_id = string
      vpc_ids    = optional(list(string), [])
    })), {})
    maintenance_window    = optional(string, null)
    backup_retention_days = optional(number, 7)
    manual_snapshot_days  = optional(number, -1)
    backup_schedule       = optional(list(string), [])
    backup_copy = optional(object({
      region               = string
      kms_key_arn          = optional(string, null)
      retention_days       = optional(number, 7)
      manual_snapshot_days = optional(number, null)
    }), null)
    final_snapshot = optional(bool, true)
    restore = optional(object({
      snapshot_id   = optional(string, null)
      snapshot_arn  = optional(string, null)
      cluster       = optional(string, null)
      owner_account = optional(string, null)
    }), null)
  })
  default = null

  validation {
    condition     = var.cluster == null || var.type == "cluster"
    error_message = "cluster is only for type cluster. Got type \"${var.type}\": use the input serverless, or set type = \"cluster\"."
  }

  validation {
    condition     = var.cluster == null ? true : length(var.cluster.endpoint_accounts) == 0 || var.cluster.multi_az || var.cluster.change_zone
    error_message = "cluster.endpoint_accounts need multi_az = true or change_zone = true."
  }

  validation {
    condition     = var.cluster == null ? true : contains(keys(local.node_ranges), var.cluster.node_type)
    error_message = "cluster.node_type must be ${join(", ", keys(local.node_ranges))}. Got \"${try(var.cluster.node_type, "null")}\"."
  }

  validation {
    condition     = var.cluster == null ? true : try(var.cluster.nodes >= local.node_ranges[var.cluster.node_type][0] && var.cluster.nodes <= local.node_ranges[var.cluster.node_type][1] && floor(var.cluster.nodes) == var.cluster.nodes, !contains(keys(local.node_ranges), var.cluster.node_type))
    error_message = "cluster.nodes for ${try(var.cluster.node_type, "null")} must be from ${try(local.node_ranges[var.cluster.node_type][0], 1)} to ${try(local.node_ranges[var.cluster.node_type][1], 128)}. Got ${try(var.cluster.nodes, "null")}."
  }

  validation {
    condition     = var.cluster == null ? true : !var.cluster.multi_az || var.cluster.nodes >= 2
    error_message = "cluster.multi_az needs at least 2 nodes. Got ${try(var.cluster.nodes, "null")}."
  }

  validation {
    condition     = var.cluster == null ? true : !var.cluster.multi_az || length(var.cluster.schedules) == 0
    error_message = "cluster.schedules need multi_az = false, because AWS cannot pause or resume a cluster in two zones."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for account in values(var.cluster.endpoint_accounts) : can(regex("^[0-9]{12}$", account.account_id)) && alltrue([for id in account.vpc_ids : can(regex("^vpc-[0-9a-f]{8,17}$", id))])])
    error_message = "cluster.endpoint_accounts need an account_id with 12 digits, and vpc_ids such as vpc-... Got ${jsonencode(try(var.cluster.endpoint_accounts, "null"))}."
  }

  validation {
    condition     = var.cluster == null ? true : var.cluster.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.cluster.maintenance_window))
    error_message = "cluster.maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC. Got \"${try(coalesce(var.cluster.maintenance_window, "null"), "null")}\"."
  }

  validation {
    condition     = var.cluster == null ? true : contains(range(1, 36), var.cluster.backup_retention_days)
    error_message = "cluster.backup_retention_days must be a whole number from 1 to 35. Got ${try(var.cluster.backup_retention_days, "null")}."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for days in compact([var.cluster.manual_snapshot_days, try(var.cluster.backup_copy.manual_snapshot_days, null)]) : tonumber(days) == -1 || tonumber(days) >= 1 && tonumber(days) <= 3653 && floor(tonumber(days)) == tonumber(days)])
    error_message = "cluster.manual_snapshot_days and cluster.backup_copy.manual_snapshot_days must be whole numbers from 1 to 3653, or -1 for ever."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for schedule in values(var.cluster.schedules) : alltrue([for time in compact([schedule.start_time, schedule.end_time]) : can(timeadd(time, "0s"))]) && (schedule.start_time == null || schedule.end_time == null ? true : try(timecmp(schedule.start_time, schedule.end_time) < 0, false))])
    error_message = "cluster.schedules: start_time and end_time look like 2027-01-31T00:00:00Z, and end_time is after start_time. Got ${jsonencode(try(var.cluster.schedules, "null"))}."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for rule in var.cluster.backup_schedule : can(regex("^(rate|cron)[(].+[)]$", rule))])
    error_message = "cluster.backup_schedule must have rules such as rate(12 hours) or cron(30 3 *). Got ${jsonencode(try(var.cluster.backup_schedule, "null"))}."
  }

  validation {
    condition     = var.cluster == null ? true : var.cluster.backup_copy == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.cluster.backup_copy.region)) && contains(range(1, 36), var.cluster.backup_copy.retention_days)
    error_message = "cluster.backup_copy needs a region such as eu-central-1, and retention_days from 1 to 35."
  }

  validation {
    condition     = var.cluster == null ? true : var.cluster.backup_copy == null ? true : (var.encryption == "customer_key") == (var.cluster.backup_copy.kms_key_arn != null) && (var.cluster.backup_copy.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.cluster.backup_copy.kms_key_arn)))
    error_message = "cluster.backup_copy.kms_key_arn must be the ARN of a key in the other Region with encryption customer_key, and must be left out with aws_key."
  }

  validation {
    condition     = var.cluster == null ? true : var.cluster.restore == null ? true : (var.cluster.restore.snapshot_id == null) != (var.cluster.restore.snapshot_arn == null)
    error_message = "cluster.restore needs exactly one of snapshot_id and snapshot_arn."
  }

  validation {
    condition     = var.cluster == null ? true : var.cluster.restore == null ? true : var.cluster.restore.owner_account == null || can(regex("^[0-9]{12}$", var.cluster.restore.owner_account))
    error_message = "cluster.restore.owner_account must be an account ID with 12 digits."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for label, schedule in var.cluster.schedules : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && length(label) <= 40 && contains(["pause", "resume"], schedule.action) && can(regex("^(cron|at)[(].+[)]$", schedule.schedule))])
    error_message = "cluster.schedules: labels have at most 40 lowercase letters, digits and single -, action is pause or resume, and schedule looks like cron(0 20 ? * MON-FRI *). Got ${jsonencode(try(var.cluster.schedules, "null"))}."
  }

  validation {
    condition     = var.cluster == null ? true : alltrue([for arn in concat(var.cluster.schedule_role.managed_policy_arns, compact([var.cluster.schedule_role.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "cluster.schedule_role.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "database_name" {
  description = "Name of the first database: lowercase letters, digits and _, at most 64. Make more databases with SQL. Cannot change for a running warehouse."
  type        = string
  default     = "analytics"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9_]{0,63}$", var.database_name)) && !contains(["awsdatacatalog", "padb_harvest", "template0", "template1", "sys"], var.database_name)
    error_message = "database_name must start with a letter, have only lowercase letters, digits and _, at most 64, and not be a name that Redshift uses itself. Got \"${var.database_name}\"."
  }
}

variable "master_user" {
  description = "Main user: name (cannot change later), secret_arn (your secret in Secrets Manager, as JSON with the key password, or only the password), secret_version_id (default: the newest) and password_version (raise it to send a new password). The password needs 8 to 64 characters with an uppercase letter, a lowercase letter and a digit, and is never in the state. Required, except with cluster.restore."
  type = object({
    name              = string
    secret_arn        = string
    secret_version_id = optional(string, null)
    password_version  = optional(number, 1)
  })
  default = null

  validation {
    condition     = (var.master_user == null) == (try(var.cluster.restore, null) != null)
    error_message = "master_user is required for a new warehouse, and must be left out with cluster.restore: the users come with the snapshot."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^[a-z][a-z0-9_]{0,127}$", var.master_user.name)) && !contains(["public", "rdsdb", "user"], var.master_user.name)
    error_message = "master_user.name must start with a letter and have at most 128 lowercase letters, digits and _. public, rdsdb and user are reserved. Got \"${try(var.master_user.name, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.master_user.secret_arn))
    error_message = "master_user.secret_arn must be the ARN of a secret in Secrets Manager. Got \"${try(var.master_user.secret_arn, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : var.master_user.password_version >= 1 && floor(var.master_user.password_version) == var.master_user.password_version
    error_message = "master_user.password_version must be a whole number from 1."
  }
}

variable "subnet_ids" {
  description = "Private subnets of one VPC in at least three zones. Two zones are enough for serverless with vpc_routing = false, and for a cluster without multi_az. Serverless with vpc_routing needs free addresses in each: 9 for up to 8 units, 37 for 128. Subnets of another VPC need a new cluster."
  type        = list(string)
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))]) && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids must be different subnet IDs, subnet-... Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = length(var.subnet_ids) >= local.zones_needed
    error_message = "subnet_ids needs at least ${local.zones_needed} subnets, in as many zones. Got ${length(var.subnet_ids)}. Two are enough for serverless with vpc_routing = false, and for a cluster without multi_az."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the warehouse, 1 to 5. They must allow port from the apps. The module opens nothing itself. Make them with network/security-group."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(var.security_group_ids) <= 5 && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs 1 to 5 security group IDs, sg-... Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "port" {
  description = "TCP port: 5431 to 5455 or 8191 to 8215. A change ends open connections."
  type        = number
  default     = 5439
  nullable    = false

  validation {
    condition     = contains(concat(range(5431, 5456), range(8191, 8216)), var.port)
    error_message = "port must be from 5431 to 5455 or from 8191 to 8215. Got ${var.port}."
  }
}

variable "vpc_routing" {
  description = "Send COPY, UNLOAD and other traffic to AWS services through your VPC, not over the internet (enhanced VPC routing). On by default. The subnets then need a way to S3: gateway_endpoints of network/vpc, and an endpoint or NAT for the other services."
  type        = bool
  default     = true
  nullable    = false
}

variable "public_access" {
  description = "Give the warehouse a public address, off by default. Then it can be reached from the internet, as far as your security groups allow it."
  type        = bool
  default     = false
  nullable    = false
}

variable "endpoints" {
  description = "Private entrances in other VPCs of this account, by your own label: subnet_ids and security_group_ids there. Paid by hour, like each VPC endpoint. A cluster needs multi_az or change_zone for it."
  type = map(object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, endpoint in var.endpoints : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && length(endpoint.subnet_ids) > 0 && length(endpoint.security_group_ids) > 0 && alltrue([for id in endpoint.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]) && alltrue([for id in endpoint.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])])
    error_message = "endpoints: labels have lowercase letters, digits and single -, and each needs subnet_ids and security_group_ids. Got ${jsonencode(var.endpoints)}."
  }

  validation {
    condition     = var.type != "cluster" || length(var.endpoints) == 0 || local.cluster.multi_az || local.cluster.change_zone
    error_message = "endpoints of a cluster need cluster.multi_az = true or cluster.change_zone = true."
  }
}

variable "encryption" {
  description = "Encryption of the data, snapshots and log groups: customer_key uses kms_key_arn, aws_key uses a key of AWS. Never off. Cannot change for a running warehouse."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key. Create it with security/kms. AWS encrypts the data again when you change it, and a cluster is read-only for that time."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed with encryption customer_key, and must be left out with aws_key."
  }
}

variable "case_sensitive" {
  description = "Names of databases, tables and columns keep capital letters. false (default) makes all lowercase. Zero-ETL from databases and DynamoDB needs true. A change counts in a cluster after a restart."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = var.case_sensitive || length(local.database_sources) == 0
    error_message = "Zero-ETL from RDS, Aurora and DynamoDB needs case_sensitive = true."
  }
}

variable "fips" {
  description = "Allow only TLS with the rules of the US government (FIPS). TLS itself is always required. A change counts in a cluster after a restart."
  type        = bool
  default     = false
  nullable    = false
}

variable "max_query_seconds" {
  description = "AWS stops a query after this time: 1 to 86399 seconds, 4 hours by default. In a cluster the time in the queue counts too."
  type        = number
  default     = 14400
  nullable    = false

  validation {
    condition     = var.max_query_seconds >= 1 && var.max_query_seconds <= 86399 && floor(var.max_query_seconds) == var.max_query_seconds
    error_message = "max_query_seconds must be a whole number from 1 to 86399. Got ${var.max_query_seconds}."
  }
}

variable "parameters" {
  description = "More settings by name. Both types: auto_mv, datestyle, query_group and search_path. serverless: enable_large_strings_opt_in, and limits of a query that start with max_, such as max_scan_row_count; do not take a key out again, set it back to its default. cluster: auto_analyze, enable_large_strings_opt_in, extra_float_digits, max_concurrency_scaling_clusters, max_cursor_result_set_size and wlm_json_configuration; some count after a restart. TLS, logs, the time of a query and capital letters have their own inputs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key in keys(var.parameters) : var.type == "cluster" ? contains(["auto_analyze", "auto_mv", "datestyle", "enable_large_strings_opt_in", "extra_float_digits", "max_concurrency_scaling_clusters", "max_cursor_result_set_size", "query_group", "search_path", "wlm_json_configuration"], key) : can(regex("^(auto_mv|datestyle|enable_large_strings_opt_in|query_group|search_path|max_[a-z_]+)$", key)) && key != "max_query_execution_time"])
    error_message = "parameters has a key that type ${var.type} does not take, or that has its own input. Got ${join(", ", keys(var.parameters))}. ${var.type == "cluster" ? "Allowed: auto_analyze, auto_mv, datestyle, enable_large_strings_opt_in, extra_float_digits, max_concurrency_scaling_clusters, max_cursor_result_set_size, query_group, search_path and wlm_json_configuration." : "Allowed: auto_mv, datestyle, enable_large_strings_opt_in, query_group, search_path and limits that start with max_. For max_query_execution_time use max_query_seconds."}"
  }
}

variable "track" {
  description = "Version of Redshift: current (default) is the newest, trailing the one before, tested for some weeks. AWS updates serverless when nothing runs, and a cluster in its maintenance_window."
  type        = string
  default     = "current"
  nullable    = false

  validation {
    condition     = contains(["current", "trailing"], var.track)
    error_message = "track must be current or trailing. Got \"${var.track}\"."
  }
}

variable "usage_limits" {
  description = "Limits of what you pay for, by your own label: type is compute (RPU-hours, only serverless), concurrency_scaling (minutes, only cluster), spectrum (TB, only cluster with ra3 nodes) or cross_region_sharing (TB); amount; period is daily, weekly or monthly (default); action is log (default), metric, or stop, which refuses more queries of this type until the period ends."
  type = map(object({
    type   = string
    amount = number
    period = optional(string, "monthly")
    action = optional(string, "log")
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, limit in var.usage_limits : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && contains(keys(local.usage_types), limit.type) && limit.amount >= 1 && floor(limit.amount) == limit.amount && contains(["daily", "weekly", "monthly"], limit.period) && contains(["log", "metric", "stop"], limit.action)])
    error_message = "usage_limits: labels have lowercase letters, digits and single -, type is ${join(" or ", keys(local.usage_types))} for type ${var.type}, amount a whole number from 1, period daily, weekly or monthly, and action log, metric or stop. Got ${jsonencode(var.usage_limits)}."
  }
}

variable "data_access" {
  description = "What SQL such as COPY, UNLOAD and CREATE EXTERNAL SCHEMA may use. With it the module makes a role and sets it as the default role. buckets by label: arn, prefix (all files) and write (false). read_databases and write_databases: Glue databases. table_buckets by label: arn and read, a list of namespaces of S3 Tables. stream_arns (Kinesis), function_arns (Lambda), secret_arns (other databases), model_arns (Bedrock), kms_key_arns of all of these, lake_formation = true for tables that Lake Formation guards, and statements for the rest. Null (default) makes no role."
  type = object({
    buckets = optional(map(object({
      arn    = string
      prefix = optional(string, "")
      write  = optional(bool, false)
    })), {})
    read_databases  = optional(list(string), [])
    write_databases = optional(list(string), [])
    table_buckets = optional(map(object({
      arn  = string
      read = list(string)
    })), {})
    stream_arns    = optional(list(string), [])
    function_arns  = optional(list(string), [])
    secret_arns    = optional(list(string), [])
    model_arns     = optional(list(string), [])
    kms_key_arns   = optional(list(string), [])
    lake_formation = optional(bool, false)
    statements = optional(map(object({
      effect    = optional(string, "Allow")
      actions   = list(string)
      resources = list(string)
      conditions = optional(list(object({
        test     = string
        variable = string
        values   = list(string)
      })), [])
    })), {})
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.data_access == null ? true : alltrue([for bucket in values(var.data_access.buckets) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", bucket.arn)) && !startswith(bucket.prefix, "/") && !strcontains(bucket.prefix, "*")])
    error_message = "data_access.buckets[*].arn must be the ARN of a bucket, and prefix must not start with / or have *."
  }

  validation {
    condition     = var.data_access == null ? true : alltrue([for bucket in values(var.data_access.table_buckets) : can(regex("^arn:aws[a-z-]*:s3tables:[a-z0-9-]+:[0-9]{12}:bucket/[a-z0-9-]{3,63}$", bucket.arn)) && length(bucket.read) > 0])
    error_message = "data_access.table_buckets[*].arn must be the ARN of a table bucket, and read needs at least one namespace."
  }

  validation {
    condition     = var.data_access == null ? true : alltrue(concat([for arn in var.data_access.stream_arns : can(regex("^arn:aws[a-z-]*:kinesis:.+:stream/.+$", arn))], [for arn in var.data_access.function_arns : can(regex("^arn:aws[a-z-]*:lambda:.+:function:.+$", arn))], [for arn in var.data_access.secret_arns : can(regex("^arn:aws[a-z-]*:secretsmanager:.+:secret:.+$", arn))], [for arn in var.data_access.model_arns : can(regex("^arn:aws[a-z-]*:bedrock:.+$", arn))], [for arn in var.data_access.kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", arn))]))
    error_message = "data_access: stream_arns, function_arns, secret_arns, model_arns and kms_key_arns must be ARNs of Kinesis streams, Lambda functions, secrets, Bedrock models and KMS keys."
  }

  validation {
    condition     = var.data_access == null ? true : alltrue([for arn in concat(var.data_access.managed_policy_arns, compact([var.data_access.permissions_boundary_arn])) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "data_access.managed_policy_arns and permissions_boundary_arn must be ARNs of IAM policies."
  }
}

variable "role_arns" {
  description = "Roles of yours that SQL may name with IAM_ROLE, besides the one of data_access. They must trust redshift.amazonaws.com and redshift-serverless.amazonaws.com. The first one is the default role when data_access is null."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.role_arns) <= 49 && alltrue([for arn in var.role_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", arn))])
    error_message = "role_arns must be at most 49 ARNs of IAM roles. Got ${jsonencode(var.role_arns)}."
  }
}

variable "integrations" {
  description = "Zero-ETL into this warehouse, by your own label: source_arn of a DynamoDB table, or of an S3 bucket whose new files are loaded by themselves. Both need a policy for redshift.amazonaws.com, see the README. RDS and Aurora start theirs with integrations of their own module: name them in allowed_sources. Another source_arn or KMS key copies everything again."
  type = map(object({
    source_arn = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, integration in var.integrations : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && can(regex("^arn:aws[a-z-]*:(dynamodb:[a-z0-9-]+:[0-9]{12}:table/[^/]+|s3:::[a-z0-9-]{3,63})$", integration.source_arn))])
    error_message = "integrations: labels have lowercase letters, digits and single -, and source_arn is the ARN of a DynamoDB table, or of a bucket without a period in its name. Got ${jsonencode(var.integrations)}."
  }
}

variable "allowed_sources" {
  description = "Who may send data here with zero-ETL: arns of RDS databases, Aurora clusters and DynamoDB tables, and creator_arns, roles or account roots of other accounts that may start it. This account may always. Taking an ARN out stops its copy."
  type = object({
    arns         = optional(list(string), [])
    creator_arns = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for arn in var.allowed_sources.arns : can(regex("^arn:aws[a-z-]*:(rds:[a-z0-9-]+:[0-9]{12}:(cluster|db):.+|dynamodb:[a-z0-9-]+:[0-9]{12}:table/[^/]+)$", arn))])
    error_message = "allowed_sources.arns must be ARNs of RDS databases, Aurora clusters or DynamoDB tables. Got ${jsonencode(var.allowed_sources.arns)}."
  }

  validation {
    condition     = alltrue([for arn in var.allowed_sources.creator_arns : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(root|role/.+)$", arn))])
    error_message = "allowed_sources.creator_arns must be ARNs of roles, or arn:aws:iam::<account>:root. Got ${jsonencode(var.allowed_sources.creator_arns)}."
  }
}

variable "shares" {
  description = "Datashares that another account may read, by your own label: share (the name in CREATE DATASHARE), account_id, and writes = true when it may also write. The share must exist in the database first."
  type = map(object({
    share      = string
    account_id = string
    writes     = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for share in values(var.shares) : length(share.share) > 0 && can(regex("^[0-9]{12}$", share.account_id))])
    error_message = "shares need the name of a datashare and an account_id with 12 digits. Got ${jsonencode(var.shares)}."
  }
}

variable "received_shares" {
  description = "Datashares of other accounts that this warehouse uses, by your own label: arn, which the other account gives you, and writes = true when it may also write."
  type = map(object({
    arn    = string
    writes = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for share in values(var.received_shares) : can(regex("^arn:aws[a-z-]*:redshift:[a-z0-9-]+:[0-9]{12}:datashare:.+/.+$", share.arn))])
    error_message = "received_shares[*].arn must be the ARN of a datashare, arn:aws:redshift:<region>:<account>:datashare:<namespace>/<name>. Got ${jsonencode(var.received_shares)}."
  }
}

variable "snapshots" {
  description = "Snapshots by hand, by your own label, such as before-upgrade, to the days to keep it: 1 to 3653, or -1 for ever. The module makes <warehouse>-<label> once, and deletes it when you take the label out. They cost money."
  type        = map(number)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for label, days in var.snapshots : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && label != "final" && (days == -1 || days >= 1 && days <= 3653) && floor(days) == days])
    error_message = "snapshots: labels have lowercase letters, digits and single - (final is taken), and days are 1 to 3653, or -1. Got ${jsonencode(var.snapshots)}."
  }
}

variable "backup" {
  description = "Adds the warehouse to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up Redshift. Null (default) adds nothing. Create the plan with storage/backup. Use it with serverless: its recovery points last only 24 hours, and are gone with the warehouse."
  type = object({
    plan_id  = string
    role_arn = string
  })
  default = null

  validation {
    condition     = var.backup == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.backup.role_arn))
    error_message = "backup.role_arn must be the ARN of an IAM role. Got \"${try(var.backup.role_arn, "null")}\"."
  }
}

variable "logs" {
  description = "Audit logs in CloudWatch, off by default and paid by size. types: connectionlog (logins), userlog (changes of users) and useractivitylog (each query, with its text), all three by default. retention_days: 3 by default, 0 never ends."
  type = object({
    create         = optional(bool, false)
    types          = optional(set(string), ["connectionlog", "useractivitylog", "userlog"])
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["connectionlog", "useractivitylog", "userlog"])) == 0
    error_message = "logs.types takes connectionlog, useractivitylog and userlog, at least one. Got ${join(", ", var.logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be 0 (never ends) or a number of days that CloudWatch Logs allows, such as 3, 30 or 365. Got ${var.logs.retention_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys of both: connections (1600) and usage_<label> for each entry of usage_limits (80 percent of its amount). serverless: capacity (the average of 30 minutes is at serverless.max_capacity), and only with a number in thresholds compute_seconds, queries_failed, queries_queued and stored_megabytes. cluster: unhealthy, cpu (80 percent), disk (80 percent), and only with a number commit_queue."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), keys(local.alarm_catalog))) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), keys(local.alarm_catalog)))}. Allowed: ${join(", ", keys(local.alarm_catalog))}."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds must be above 0. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about a cluster to an SNS topic, by your own label, off by default. Only for type cluster: AWS sends those of serverless to EventBridge. events: configuration, management, monitoring, pending and security, all by default. severity: ERROR (default) or INFO, which sends every event. enabled = false pauses it. The topic and its key must allow Redshift to send, see the README."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["configuration", "management", "monitoring", "pending", "security"])
    severity      = optional(string, "ERROR")
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.type == "cluster" || length(var.alerts) == 0
    error_message = "alerts work only with type cluster. For serverless AWS sends events to EventBridge: use alarms, or a rule of integration/eventbridge/rules."
  }

  validation {
    condition     = alltrue([for label, alert in var.alerts : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label)) && can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts: labels have lowercase letters, digits and single -, and sns_topic_arn is the ARN of a standard SNS topic, not FIFO."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, ["configuration", "management", "monitoring", "pending", "security"])) == 0 && contains(["ERROR", "INFO"], alert.severity)])
    error_message = "alerts[*].events takes configuration, management, monitoring, pending and security, at least one, and severity ERROR or INFO."
  }
}
