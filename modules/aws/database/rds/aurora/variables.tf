variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. Cannot change for a running cluster."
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

variable "cluster_name" {
  description = "Own name of the cluster, for when <application>-<environment>-<name> is too long, or to keep the name of an older cluster. Each cluster of a global database needs another name, also in another Region. It is part of the endpoint. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }

  validation {
    condition     = length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")) <= 63
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" has more than 63 characters. Set cluster_name to a shorter name."
  }
}

variable "tags" {
  description = "Additional tags for everything that takes tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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
  description = "aurora-postgresql or aurora-mysql. Cannot change for a running cluster."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["aurora-mysql", "aurora-postgresql"], var.engine)
    error_message = "engine must be aurora-postgresql or aurora-mysql. Got \"${var.engine}\"."
  }
}

variable "engine_version" {
  description = "Full version, such as 17.7 for aurora-postgresql, 8.4.mysql_aurora.8.4.7 or 8.0.mysql_aurora.3.10.0 for aurora-mysql, or 16.11-limitless together with limitless. A higher one upgrades in place, with a short outage. In a global database the call with global.create upgrades all clusters; give every call the same version. If AWS already runs a newer minor version, nothing happens."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex(var.engine == "aurora-mysql" ? "^8\\.(0\\.mysql_aurora\\.3|4\\.mysql_aurora\\.8\\.4)\\.[0-9]+(\\.[0-9]+)?$" : "^(1[5-9]|[2-9][0-9])\\.[0-9]+(-limitless)?$", var.engine_version))
    error_message = "engine_version \"${var.engine_version}\" does not fit ${var.engine}. Allowed: 15.x or later for aurora-postgresql, such as 17.7, and 8.0.mysql_aurora.3.x.y or 8.4.mysql_aurora.8.4.x for aurora-mysql. Older major versions are in extended support, or soon will be."
  }
}

variable "instance_class" {
  description = "Size of the instances: db.serverless grows and shrinks with the load, or a fixed class such as db.r8g.large. db.t3 and db.t4g are for tests. A change restarts the instance."
  type        = string
  default     = "db.serverless"
  nullable    = false

  validation {
    condition     = alltrue([for class in concat([var.instance_class], [for instance in values(var.instances == null ? {} : var.instances) : try(instance.instance_class, null) == null ? var.instance_class : instance.instance_class]) : can(regex("^db\\.(serverless|t3\\.(medium|large)|t4g\\.(medium|large)|(r[5-9]|x[2-9])[a-z]*\\.(large|[0-9]*xlarge))$", class))])
    error_message = "instance_class must be db.serverless, a db.r class from r5, a db.x class from x2, or db.t3 or db.t4g with medium or large. Got \"${var.instance_class}\" and ${jsonencode(try({ for label, instance in var.instances : label => try(instance.instance_class, null) }, {}))}."
  }
}

variable "instances" {
  description = "The instances, by a label of yours: 1 to 16, one by default (a). AWS makes one the writer and the others readers. When the only instance fails, the cluster is down until AWS has it back. For high availability add a second entry: it reads, and takes over. instance_class: for this one only. promotion_tier: 0 to 15, the lowest becomes the writer first; serverless readers in 0 and 1 have the size of the writer. availability_zone: AWS picks one if not set; a change makes a new instance."
  type = map(object({
    instance_class    = optional(string, null)
    promotion_tier    = optional(number, 1)
    availability_zone = optional(string, null)
  }))
  default = null

  validation {
    condition     = var.instances == null ? true : length(var.instances) >= 1 && length(var.instances) <= 16 && alltrue([for label, instance in var.instances : instance != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label))])
    error_message = "instances needs 1 to 16 entries that are not null. Labels have lowercase letters, digits and single -. Got ${jsonencode(try(keys(var.instances), null))}."
  }

  validation {
    condition     = var.instances == null ? true : alltrue([for instance in values(var.instances) : try(contains(range(16), instance.promotion_tier), false)])
    error_message = "instances[*].promotion_tier must be a whole number from 0 to 15. Got ${jsonencode(try({ for label, instance in var.instances : label => try(instance.promotion_tier, null) }, null))}."
  }

  validation {
    condition     = var.instances == null ? true : alltrue([for instance in values(var.instances) : try(instance.availability_zone, null) == null || can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", instance.availability_zone))])
    error_message = "instances[*].availability_zone must be a zone such as eu-central-1a. Got ${jsonencode(try({ for label, instance in var.instances : label => try(instance.availability_zone, null) }, null))}."
  }
}

variable "serverless" {
  description = "Limits for every db.serverless instance, in ACU (about 2 GiB of memory each), in steps of 0.5. min_capacity 0 pauses an instance without connections after pause_after_seconds (300 to 86400, 300 by default); the next connection waits about 15 seconds. 0.5 or more never pauses. Older versions cannot pause, and the plan says so."
  type = object({
    min_capacity        = optional(number, 0)
    max_capacity        = optional(number, 4)
    pause_after_seconds = optional(number, null)
  })
  default = null

  validation {
    condition     = var.serverless == null ? true : local.has_serverless
    error_message = "serverless is set, but no instance has the class db.serverless. Leave serverless out, or change instance_class."
  }

  validation {
    condition     = var.serverless == null ? true : var.serverless.min_capacity >= 0 && var.serverless.max_capacity >= 1 && var.serverless.max_capacity <= 256 && var.serverless.min_capacity <= var.serverless.max_capacity && floor(var.serverless.min_capacity * 2) == var.serverless.min_capacity * 2 && floor(var.serverless.max_capacity * 2) == var.serverless.max_capacity * 2
    error_message = "serverless needs min_capacity from 0 and max_capacity from 1 to 256, in steps of 0.5, and min_capacity not above max_capacity. Got ${jsonencode(var.serverless)}."
  }

  validation {
    condition     = try(var.serverless.pause_after_seconds, null) == null ? true : var.serverless.min_capacity == 0 && var.serverless.pause_after_seconds >= 300 && var.serverless.pause_after_seconds <= 86400 && floor(var.serverless.pause_after_seconds) == var.serverless.pause_after_seconds
    error_message = "serverless.pause_after_seconds must be a whole number from 300 to 86400, and works only with min_capacity 0. Got ${jsonencode(var.serverless)}."
  }

  validation {
    condition     = coalesce(try(var.serverless.min_capacity, null), 0) > 0 || !local.has_serverless || !can(regex("^(8\\.0\\.mysql_aurora\\.3\\.0?[0-7](\\.|$)|15\\.[0-6]$|16\\.[0-2]$|17\\.[0-3]$|18\\.[0-2]$)", var.engine_version))
    error_message = "engine_version ${var.engine_version} cannot pause. Set serverless = { min_capacity = 0.5 }, or use at least 15.7, 16.3, 17.4, 18.3 or 8.0.mysql_aurora.3.08.0."
  }
}

variable "limitless" {
  description = "Aurora PostgreSQL Limitless Database: one database whose tables are spread over many instances that AWS manages. Off by default. min_capacity (16) to max_capacity (16 to 6144) in ACU for all of them together; the minimum always runs and costs money. standby_copies: 0, 1 or 2 more copies in other zones, each costs the full compute again. Only for a new cluster, forever. The module then turns on io_optimized, insights with 31 days, enhanced_monitoring and the PostgreSQL log, because AWS needs them."
  type = object({
    min_capacity   = optional(number, 16)
    max_capacity   = number
    standby_copies = optional(number, 0)
  })
  default = null

  validation {
    condition     = (var.limitless != null) == endswith(var.engine_version, "-limitless") && (var.limitless == null || var.engine == "aurora-postgresql")
    error_message = "limitless needs engine = \"aurora-postgresql\" and an engine_version that ends with -limitless, such as 16.11-limitless. Such a version works only with limitless. Got ${var.engine} ${var.engine_version} ${var.limitless == null ? "without" : "with"} limitless."
  }

  validation {
    condition     = var.limitless == null ? true : try(var.limitless.min_capacity >= 16 && var.limitless.max_capacity >= var.limitless.min_capacity && var.limitless.max_capacity <= 6144, false)
    error_message = "limitless needs min_capacity from 16 and max_capacity up to 6144, not below min_capacity. Got ${jsonencode(var.limitless)}."
  }

  validation {
    condition     = var.limitless == null ? true : contains([0, 1, 2], var.limitless.standby_copies) && (var.limitless.standby_copies < 2 || length(var.subnet_ids) >= 3)
    error_message = "limitless.standby_copies must be 0, 1 or 2, and 2 needs subnet_ids in three zones. Got ${jsonencode(var.limitless)} and ${length(var.subnet_ids)} subnets."
  }
}

variable "reader_auto_scaling" {
  description = "AWS adds and removes readers, off by default. max_readers counts all readers, also those in instances, which always stay. cpu_percent: the CPU to keep, as the average of all readers. wait_after_adding_seconds and wait_after_removing_seconds: how long AWS waits after it added or removed a reader, 0 to 86400, 300 by default. New readers have the class of the writer. Not with db.serverless. schedules: another min and max number of readers at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours. start and end, in UTC such as 2027-11-20T00:00:00Z, limit a schedule to these dates."
  type = object({
    max_readers                 = number
    cpu_percent                 = optional(number, 60)
    wait_after_removing_seconds = optional(number, 300)
    wait_after_adding_seconds   = optional(number, 300)
    schedules = optional(map(object({
      expression = string
      timezone   = optional(string, "UTC")
      min        = number
      max        = number
      start      = optional(string, null)
      end        = optional(string, null)
    })), {})
  })
  default = null

  validation {
    condition     = var.reader_auto_scaling == null ? true : alltrue([for label, item in var.reader_auto_scaling.schedules : try(can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)) && floor(item.min) == item.min && floor(item.max) == item.max && item.min <= item.max && item.min >= length(local.instances) - 1 && item.max <= 15, false)])
    error_message = "reader_auto_scaling.schedules need labels of lowercase letters, digits and single -, expression cron(...), rate(...) or at(...), a timezone such as Europe/Berlin, and whole numbers min and max: min not below the readers in instances, max not above 15. Got ${jsonencode(try(var.reader_auto_scaling.schedules, null))}."
  }

  validation {
    condition = var.reader_auto_scaling == null ? true : alltrue([
      for schedule in values(var.reader_auto_scaling.schedules) : alltrue([for time in [schedule.start, schedule.end] : time == null ? true : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", time)) && can(formatdate("YYYY", time))])
      && (schedule.start == null || schedule.end == null ? true : try(timecmp(schedule.start, schedule.end) < 0, false))
    ])
    error_message = "reader_auto_scaling.schedules take start and end in UTC, such as 2027-11-20T00:00:00Z, and start must be before end. Got ${jsonencode(try({ for label, schedule in var.reader_auto_scaling.schedules : label => [schedule.start, schedule.end] }, null))}."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : alltrue([for seconds in [var.reader_auto_scaling.wait_after_removing_seconds, var.reader_auto_scaling.wait_after_adding_seconds] : seconds == null ? true : seconds >= 0 && seconds <= 86400 && floor(seconds) == seconds])
    error_message = "reader_auto_scaling.wait_after_removing_seconds and wait_after_adding_seconds must be whole numbers from 0 to 86400. Got ${jsonencode(var.reader_auto_scaling)}."
  }

  validation {
    condition     = var.reader_auto_scaling == null || var.limitless != null ? true : length(local.instances) >= 2 && !local.has_serverless
    error_message = "reader_auto_scaling needs at least two entries in instances, because AWS measures the readers, and no db.serverless: a serverless reader grows by itself."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : try(contains(range(16), var.reader_auto_scaling.max_readers), false) && var.reader_auto_scaling.max_readers >= length(local.instances) - 1
    error_message = "reader_auto_scaling.max_readers must be a whole number from ${length(local.instances) - 1}, the readers in instances, to 15. Got ${jsonencode(var.reader_auto_scaling)}."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : var.reader_auto_scaling.cpu_percent > 0 && var.reader_auto_scaling.cpu_percent <= 100
    error_message = "reader_auto_scaling.cpu_percent must be above 0 and at most 100. Got ${jsonencode(var.reader_auto_scaling)}."
  }
}

variable "endpoints" {
  description = "Extra addresses for a part of the instances, by a label of yours. type: reader (default) or any, which can also reach the writer. instances: only these labels of instances. excluded_instances: all but these, also readers that come later. Without both: all."
  type = map(object({
    type               = optional(string, "reader")
    instances          = optional(set(string), [])
    excluded_instances = optional(set(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, endpoint in var.endpoints : endpoint != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && try(contains(["reader", "any"], endpoint.type), false)])
    error_message = "endpoints: labels have lowercase letters, digits and single -, and type is reader or any. Got ${jsonencode({ for label, endpoint in var.endpoints : label => try(endpoint.type, null) })}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try((length(endpoint.instances) == 0 || length(endpoint.excluded_instances) == 0) && length(setsubtract(setunion(endpoint.instances, endpoint.excluded_instances), keys(local.instances))) == 0, false)])
    error_message = "endpoints[*] takes instances or excluded_instances, not both, with labels from instances: ${join(", ", keys(local.instances))}. Got ${jsonencode(var.endpoints)}."
  }
}

variable "subnet_ids" {
  description = "Your private subnets, in at least two zones of one VPC. The module cannot move a running cluster to another VPC."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) >= 2 && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids) && alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids needs 2 to 20 different subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the database. They must allow the output port from the apps. The module opens nothing itself."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(distinct(var.security_group_ids)) == length(var.security_group_ids) && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs at least one security group ID, each only once. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "port" {
  description = "Port of the database, 1150 to 65535. By default 5432 for PostgreSQL and 3306 for MySQL. A change restarts all instances at once."
  type        = number
  default     = null

  validation {
    condition     = var.port == null ? true : var.port >= 1150 && var.port <= 65535 && floor(var.port) == var.port
    error_message = "port must be a whole number from 1150 to 65535. Got ${coalesce(var.port, 0)}."
  }
}

variable "public_access" {
  description = "true gives the instances public addresses. The database is then on the internet: only your security groups and the logins protect it. Needs public subnets. Off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "proxy" {
  description = "RDS Proxy in front of the cluster, off by default: it costs money also without traffic, and keeps serverless instances awake. proxy = {} takes iam_users, subnets, security groups, key and tags of the database. name: own name, else that of the cluster. iam_users and secrets: who may log in. endpoints: more addresses; role read_only (default) is for reads. role, managed_policy_arns and permissions_boundary_arn are for the role of the proxy only. The README of database/rds/proxy explains each field."
  type = object({
    name      = optional(string, null)
    iam_users = optional(set(string), null)
    secrets = optional(map(object({
      arn         = string
      kms_key_arn = optional(string, null)
      iam_login   = optional(bool, true)
    })), {})
    subnet_ids               = optional(list(string), null)
    security_group_ids       = optional(list(string), null)
    role                     = optional(object({ arn = string }), null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
    endpoints = optional(map(object({
      role               = optional(string, "read_only")
      subnet_ids         = optional(list(string), null)
      security_group_ids = optional(list(string), null)
    })), {})
    pool = optional(object({
      max_connections_percent      = optional(number, null)
      max_idle_connections_percent = optional(number, null)
      borrow_timeout_seconds       = optional(number, 120)
      init_query                   = optional(string, null)
      ignore_set_statements        = optional(bool, false)
    }), {})
    idle_client_timeout_seconds = optional(number, 1800)
    logs = optional(object({
      retention_days = optional(number, 3)
    }), {})
    alarms = optional(object({
      create        = optional(bool, false)
      sns_topic_arn = optional(string, null)
      disabled      = optional(set(string), [])
      thresholds    = optional(map(number), {})
    }), {})
    alerts = optional(map(object({
      sns_topic_arn = string
      events        = optional(set(string), ["deleted", "no_addresses", "target_removed", "throttled"])
      enabled       = optional(bool, true)
    })), {})
  })
  default = null

  validation {
    condition     = var.proxy == null ? true : length(var.proxy.iam_users == null ? var.iam_users : var.proxy.iam_users) + length(var.proxy.secrets) > 0
    error_message = "proxy needs at least one database user: iam_users of the database, proxy.iam_users or proxy.secrets."
  }

  validation {
    condition     = var.proxy == null ? true : length(var.proxy.security_group_ids == null ? var.security_group_ids : var.proxy.security_group_ids) <= 5
    error_message = "A proxy takes at most 5 security groups, and uses those of the database by default. Set proxy.security_group_ids."
  }

  validation {
    condition     = var.proxy == null ? true : var.iam_login || length(var.proxy.iam_users == null ? [] : var.proxy.iam_users) == 0
    error_message = "proxy.iam_users needs iam_login = true, because the proxy then logs in to the database with IAM. Or use proxy.secrets."
  }

  validation {
    condition     = var.proxy == null || !can(regex("^(8\\.0\\.mysql_aurora\\.3\\.0?0(\\.|$)|15\\.[01]$|16\\.0$|17\\.[0-3]$|18\\.[0-2]$)", var.engine_version))
    error_message = "RDS Proxy does not take engine_version ${var.engine_version}. It needs at least 15.2, 16.1, 17.4 or 18.3, or 8.0.mysql_aurora.3.01.0."
  }

  validation {
    condition     = var.proxy == null || length(local.instances) >= 2 || !try(var.global.create, true) || !anytrue([for endpoint in values(try(var.proxy.endpoints, {})) : try(endpoint.role == "read_only", false)])
    error_message = "proxy.endpoints with role read_only needs a reader: add a second entry to instances, or use role = \"read_write\"."
  }

  validation {
    condition     = var.proxy == null || try(var.global.create, true) || anytrue([for endpoint in values(try(var.proxy.endpoints, {})) : try(endpoint.role == "read_only", false)])
    error_message = "A cluster that joins a global database has no writer, and the main address of its proxy refuses every query. Add an address for reads: proxy = { endpoints = { reader = {} } }."
  }
}

variable "encryption" {
  description = "Encryption at rest: customer_key uses kms_key_arn, aws_key uses the AWS key for RDS. It cannot be off. Cannot change for a running cluster."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption is \"${var.encryption}\". Allowed: customer_key, aws_key."
  }
}

variable "kms_key_arn" {
  description = "ARN or ID of your KMS key, in the Region of the cluster. Required while encryption is customer_key. Used for the data, backups, insights, logs, the activity stream and zero-ETL. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)?(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\". Allowed: a KMS key ARN or key ID, not an alias."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is \"${coalesce(var.kms_key_arn, "null")}\" and encryption is \"${var.encryption}\". Set kms_key_arn with customer_key, and leave it out with aws_key."
  }
}

variable "database_name" {
  description = "First database, made with the cluster. None by default; PostgreSQL always has postgres. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = var.database_name == null ? true : can(regex(var.engine == "aurora-mysql" ? "^[A-Za-z][A-Za-z0-9_]{0,63}$" : "^[A-Za-z][A-Za-z0-9_]{0,62}$", var.database_name))
    error_message = "database_name must start with a letter and have at most 64 letters, digits and _, or 63 with aurora-postgresql. Got \"${coalesce(var.database_name, "null")}\"."
  }

  validation {
    condition     = var.database_name == null || try(var.global.create, true)
    error_message = "database_name must be left out in a cluster that joins a global database: it gets all data from the first cluster."
  }
}

variable "master_user" {
  description = "Main user. name: cannot change later. secret_arn: your secret, as JSON with the key password, or only the password (8 to 41 characters). secret_version_id: one version, else the newest. password_version: raise it to send a new password. The password is never in the state. Required, except with restore or for a cluster that joins a global database."
  type = object({
    name              = string
    secret_arn        = string
    secret_version_id = optional(string, null)
    password_version  = optional(number, 1)
  })
  default = null

  validation {
    condition     = var.master_user != null || var.restore != null || !try(var.global.create, true)
    error_message = "master_user is required for a new cluster. Only a restored cluster keeps its user and password."
  }

  validation {
    condition     = var.master_user == null || try(var.global.create, true)
    error_message = "master_user must be left out in a cluster that joins a global database: it has the users of the first cluster."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^[A-Za-z][A-Za-z0-9]{0,15}$", var.master_user.name)) && !contains(var.engine == "aurora-mysql" ? ["rdsadmin"] : ["admin", "rdsadmin"], lower(var.master_user.name))
    error_message = "master_user.name must start with a letter and have at most 16 letters and digits. rdsadmin is reserved, and admin too with aurora-postgresql. Got \"${try(var.master_user.name, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+$", var.master_user.secret_arn))
    error_message = "master_user.secret_arn must be the ARN of a secret in Secrets Manager. Got \"${try(var.master_user.secret_arn, "null")}\"."
  }

  validation {
    condition     = var.master_user == null ? true : var.master_user.password_version >= 1 && floor(var.master_user.password_version) == var.master_user.password_version
    error_message = "master_user.password_version must be a whole number from 1. Got ${try(var.master_user.password_version, 0)}."
  }
}

variable "iam_login" {
  description = "Lets database users log in with IAM and a short token, not a password. On by default, without cost. Each user must also be allowed inside the database, see the README."
  type        = bool
  default     = true
  nullable    = false
}

variable "iam_users" {
  description = "Names of database users for the output connect_policy_json. The module does not make them in the database."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for user in var.iam_users : can(regex("^[A-Za-z0-9_][A-Za-z0-9_.@-]{0,62}$", user))])
    error_message = "iam_users must be names of database users, without *. Got ${jsonencode(var.iam_users)}."
  }

  validation {
    condition     = length(var.iam_users) == 0 || var.iam_login
    error_message = "iam_users needs iam_login = true."
  }
}

variable "data_api" {
  description = "RDS Data API: SQL over HTTPS with IAM, without a connection in the VPC. The address belongs to AWS and is reachable from the internet with the right IAM policy. Off by default. Not with db.t classes."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.data_api || !anytrue([for class in values(local.instance_classes) : startswith(class, "db.t")])
    error_message = "data_api does not work with db.t3 and db.t4g. Use db.serverless or a db.r class."
  }
}

variable "parameters" {
  description = "Settings of the database engine for the whole cluster: name to value. Some change at once, most need a restart of the instances, see the README. The module sets the ones that force TLS, and those that integrations need."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition = length(setintersection(keys(var.parameters), concat(
      ["rds.force_ssl", "require_secure_transport"],
      length(var.integrations) == 0 ? [] : [
        "aurora.enhanced_logical_replication", "aurora.logical_replication_backup", "aurora.logical_replication_globaldb", "aurora_enhanced_binlog", "binlog_backup",
        "binlog_format", "binlog_replication_globaldb", "binlog_row_image", "binlog_row_metadata", "binlog_row_value_options", "binlog_transaction_compression",
        "rds.logical_replication",
      ],
    ))) == 0
    error_message = "parameters must not have rds.force_ssl or require_secure_transport, because TLS is always forced, and with integrations not the replication parameters, which zero-ETL fixes. Got ${join(", ", keys(var.parameters))}."
  }

  validation {
    condition     = alltrue([for name, value in var.parameters : value != null && can(regex("^[a-z][A-Za-z0-9_.]*$", name))])
    error_message = "parameters must be names of parameters with values that are not null. Got ${join(", ", keys(var.parameters))}."
  }

  validation {
    condition = length(setsubtract(
      [for version in split(",", "${coalesce(lookup(var.parameters, "ssl_min_protocol_version", null), "TLSv1.2")},${coalesce(lookup(var.parameters, "tls_version", null), "TLSv1.2")}") : trimspace(version)],
      ["TLSv1.2", "TLSv1.3"],
    )) == 0
    error_message = "parameters.ssl_min_protocol_version and tls_version take only TLSv1.2 and TLSv1.3. Got ${jsonencode({ for name, value in var.parameters : name => value if contains(["ssl_min_protocol_version", "tls_version"], name) })}."
  }
}

variable "associated_roles" {
  description = "Roles that the database uses for other services: feature to role ARN. aurora-postgresql: s3Import, s3Export, Lambda, Comprehend, SageMaker or Bedrock. aurora-mysql: a label of yours; also name the role in parameters, such as aws_default_s3_role. Each role once."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = var.engine == "aurora-mysql" || length(setsubtract(keys(var.associated_roles), ["Bedrock", "Comprehend", "Lambda", "SageMaker", "s3Export", "s3Import"])) == 0
    error_message = "associated_roles for aurora-postgresql takes Bedrock, Comprehend, Lambda, SageMaker, s3Export and s3Import. Got ${join(", ", keys(var.associated_roles))}."
  }

  validation {
    condition     = alltrue([for arn in values(var.associated_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))]) && length(distinct(values(var.associated_roles))) == length(var.associated_roles)
    error_message = "associated_roles must be ARNs of different IAM roles: one role for each feature. Got ${jsonencode(var.associated_roles)}."
  }
}

variable "integrations" {
  description = "Zero-ETL: AWS copies the data all the time to Amazon Redshift or a SageMaker lakehouse, by a label of yours. target_arn: the Redshift namespace or Glue catalog, in the same Region. data_filter: such as include: orders.public.*; required for aurora-postgresql, all tables by default for aurora-mysql. Changes parameters that need a restart in a running cluster."
  type = map(object({
    target_arn  = string
    data_filter = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, integration in var.integrations : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && can(regex("^arn:aws[a-z-]*:(redshift:[a-z0-9-]+:[0-9]{12}:namespace:.+|redshift-serverless:[a-z0-9-]+:[0-9]{12}:namespace/.+|glue:[a-z0-9-]+:[0-9]{12}:catalog.*)$", integration.target_arn))])
    error_message = "integrations: labels have lowercase letters, digits and single -, and target_arn is the ARN of a Redshift namespace, a Redshift Serverless namespace or a Glue catalog. Got ${jsonencode({ for label, integration in var.integrations : label => try(integration.target_arn, null) })}."
  }

  validation {
    condition     = var.engine == "aurora-mysql" || alltrue([for integration in values(var.integrations) : try(length(integration.data_filter) > 0, false)])
    error_message = "integrations[*].data_filter is required for aurora-postgresql, such as \"include: orders.public.*\"."
  }

  validation {
    condition     = length(var.integrations) == 0 || !can(regex("^(8\\.4\\.|8\\.0\\.mysql_aurora\\.3\\.0?([0-4](\\.|$)|5\\.[01]$)|15\\.|16\\.[0-3]$|17\\.[0-3]$|18\\.[0-2]$)", var.engine_version))
    error_message = "integrations need at least 16.4, 17.4 or 18.3 of aurora-postgresql, or 8.0.mysql_aurora.3.05.2 of aurora-mysql, and not 8.4. Got ${var.engine_version}."
  }

  validation {
    condition     = length(var.integrations) == 0 || try(var.global.create, true)
    error_message = "integrations do not work in a cluster that joins a global database. Set them in the call of the primary."
  }
}

variable "activity_stream" {
  description = "Sends all database activity to a Kinesis stream that AWS makes, for audits: null (off, the default), async, or sync (aurora-postgresql only: safer and slower). Kinesis costs money. Needs customer_key and db.r or db.x2g instances, no serverless. Every change of it restarts the cluster at once."
  type        = string
  default     = null

  validation {
    condition     = var.activity_stream == null ? true : contains(var.engine == "aurora-mysql" ? ["async"] : ["async", "sync"], var.activity_stream)
    error_message = "activity_stream must be null, async, or sync with aurora-postgresql. Got \"${coalesce(var.activity_stream, "null")}\"."
  }

  validation {
    condition     = var.activity_stream == null || var.encryption == "customer_key"
    error_message = "activity_stream needs your own key: encryption = \"customer_key\" and kms_key_arn. AWS does not accept its own key here."
  }

  validation {
    condition     = var.activity_stream == null || alltrue([for class in values(local.instance_classes) : can(regex(var.engine == "aurora-mysql" ? "^db\\.(r8g|r7g|r7i|r6g|r6i|r5|x2g)\\." : "^db\\.(r8g|r7g|r7i|r6g|r6i|r6id|r5|x2g)\\.", class))])
    error_message = "activity_stream works only when every instance is a db.r5, r6g, r6i, r7g, r7i, r8g or x2g, or db.r6id with aurora-postgresql. Got ${jsonencode(local.instance_classes)}."
  }
}

variable "global" {
  description = "Global database over several Regions, off by default. First call: create = true; the global database is <cluster name>-global. Second call, in another Region: id from the output global_id of the first call, and primary_region. write_forwarding: a cluster that is not the primary passes writes on. A failover changes the roles, and the next plan keeps them."
  type = object({
    create           = optional(bool, false)
    id               = optional(string, null)
    primary_region   = optional(string, null)
    write_forwarding = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.global == null ? true : var.global.create ? var.global.id == null && var.global.primary_region == null : var.global.id != null && var.global.primary_region != null
    error_message = "global takes create = true, or id and primary_region to join. Got create = ${try(var.global.create, false)}."
  }

  validation {
    condition     = !try(var.global.create, false) || length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")) <= 56
    error_message = "A cluster with global.create has a name of at most 56 characters, because the global database is <cluster name>-global. Set a shorter cluster_name."
  }

  validation {
    condition     = try(var.global.id, null) == null ? true : can(regex("^[A-Za-z][A-Za-z0-9-]{0,62}$", var.global.id))
    error_message = "global.id must be the name of a global database, from the output global_id. Got \"${try(coalesce(var.global.id, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.global.primary_region, null) == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.global.primary_region))
    error_message = "global.primary_region must be a Region such as eu-central-1. Got \"${try(coalesce(var.global.primary_region, "null"), "null")}\"."
  }

  validation {
    condition     = var.global == null || !anytrue([for class in values(local.instance_classes) : startswith(class, "db.t")])
    error_message = "global does not work with db.t3 and db.t4g. Use db.serverless or a db.r class."
  }

  validation {
    condition     = var.global == null || var.restore == null
    error_message = "global does not work together with restore. Restore first, then remove restore and set global: the running cluster becomes the primary."
  }

  validation {
    condition     = try(var.global.create, true) || var.reader_auto_scaling == null
    error_message = "reader_auto_scaling does not work in a cluster that joins a global database."
  }
}

variable "restore" {
  description = "Fills a new cluster with old data. snapshot_id: name or ARN of a snapshot. Or source_cluster_id: name of a cluster, or ARN if it is shared by another account; with time in UTC (else the newest), or clone = true for a fast copy that shares the storage. Only for a new cluster: later changes do nothing."
  type = object({
    snapshot_id       = optional(string, null)
    source_cluster_id = optional(string, null)
    time              = optional(string, null)
    clone             = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.restore == null ? true : (var.restore.snapshot_id == null) != (var.restore.source_cluster_id == null)
    error_message = "restore needs snapshot_id or source_cluster_id, and not both."
  }

  validation {
    condition     = var.restore == null ? true : (var.restore.time == null || var.restore.source_cluster_id != null && !var.restore.clone && can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", var.restore.time))) && (!var.restore.clone || var.restore.source_cluster_id != null)
    error_message = "restore.time must look like 2026-12-01T10:30:00Z. time and clone work only with source_cluster_id, and not together: a clone always has the newest data."
  }
}

variable "backup_retention_days" {
  description = "Days to go back to any second, 1 to 35. Backups cannot be off."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.backup_retention_days >= 1 && var.backup_retention_days <= 35 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number from 1 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Daily time for the backup in UTC, at least 30 minutes, such as 02:00-03:00. Not in the maintenance window. By default AWS picks one."
  type        = string
  default     = null

  validation {
    condition     = var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window))
    error_message = "backup_window must look like 02:00-03:00, in UTC. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition = var.backup_window == null ? true : try((
      tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
      -tonumber(substr(var.backup_window, 0, 2)) * 60 - tonumber(substr(var.backup_window, 3, 2)) + 1440
    ) % 1440 >= 30, true)
    error_message = "backup_window must be at least 30 minutes long. Got \"${coalesce(var.backup_window, "null")}\"."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, at least 30 minutes, such as sun:03:00-sun:04:00. By default AWS picks one."
  type        = string
  default     = null

  validation {
    condition     = var.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window))
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }

  validation {
    condition = var.maintenance_window == null ? true : try((
      index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 10, 3)) * 1440
      -index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 0, 3)) * 1440
      + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2))
      -tonumber(substr(var.maintenance_window, 4, 2)) * 60 - tonumber(substr(var.maintenance_window, 7, 2)) + 10080
    ) % 10080 >= 30, true)
    error_message = "maintenance_window must be at least 30 minutes long. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "updates" {
  description = "auto_minor: AWS installs new minor versions in the maintenance window; not in a global database. allow_major: must be true to raise the major version; needs immediately, and there is no way back. immediately: do not wait for the maintenance window."
  type = object({
    auto_minor  = optional(bool, true)
    allow_major = optional(bool, false)
    immediately = optional(bool, false)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.updates.allow_major || var.updates.immediately
    error_message = "updates.allow_major needs immediately = true, so that the version and its parameter group change together."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the cluster and the global database. On by default. The instances are not protected, see the README."
  type        = bool
  default     = true
  nullable    = false
}

variable "final_snapshot" {
  description = "Makes a last snapshot when the cluster is deleted. On by default. It stays in the account and costs money until you delete it."
  type        = bool
  default     = true
  nullable    = false
}

variable "io_optimized" {
  description = "Aurora I/O-Optimized: no charge for reads and writes, but a higher price for instances and storage. Off by default. AWS lets you turn it on once in 30 days. Always on with limitless."
  type        = bool
  default     = null
}

variable "insights" {
  description = "Database Insights: standard keeps 7 days of load data without a charge, advanced keeps 15 months and costs money, off turns it off. aurora-mysql on db.t3 needs off. With limitless, standard keeps 31 days, which costs money."
  type        = string
  default     = "standard"
  nullable    = false

  validation {
    condition     = contains(["standard", "advanced", "off"], var.insights)
    error_message = "insights must be standard, advanced or off. Got \"${var.insights}\"."
  }

  validation {
    condition     = var.insights == "off" || var.engine == "aurora-postgresql" || !anytrue([for class in values(local.instance_classes) : startswith(class, "db.t3.")])
    error_message = "insights must be off for aurora-mysql on db.t3: AWS does not support it there."
  }
}

variable "enhanced_monitoring" {
  description = "Values of the operating system of each instance in CloudWatch Logs. interval_seconds: 0 (off, the default), 1, 5, 10, 15, 30 or 60, and 60 by default with limitless. It costs the price of the logs. They go to the group RDSOSMetrics, which all databases of the account share."
  type = object({
    interval_seconds = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains([0, 1, 5, 10, 15, 30, 60], coalesce(var.enhanced_monitoring.interval_seconds, 0))
    error_message = "enhanced_monitoring.interval_seconds must be 0, 1, 5, 10, 15, 30 or 60. Got ${coalesce(var.enhanced_monitoring.interval_seconds, 0)}."
  }
}

variable "role" {
  description = "Your own role for enhanced_monitoring, as { arn }. It must trust monitoring.rds.amazonaws.com. By default the module makes one with the AWS policy for it."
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

  validation {
    condition     = local.monitoring_seconds > 0 || var.role == null && length(var.managed_policy_arns) == 0 && var.permissions_boundary_arn == null
    error_message = "role, managed_policy_arns and permissions_boundary_arn are only for enhanced_monitoring, which is off."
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

variable "logs" {
  description = "Database logs in CloudWatch, off by default, and always on with limitless. types: postgresql, instance and iam-db-auth-error for aurora-postgresql (default postgresql); audit, error, general, slowquery, instance and iam-db-auth-error for aurora-mysql (default error). The module turns on the audit, general and slowquery log in the engine too. retention_days: 0 never ends."
  type = object({
    create         = optional(bool, null)
    types          = optional(set(string), null)
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.logs.types == null ? true : length(var.logs.types) > 0 && length(setsubtract(var.logs.types, var.engine == "aurora-mysql" ? ["audit", "error", "general", "iam-db-auth-error", "instance", "slowquery"] : ["iam-db-auth-error", "instance", "postgresql"])) == 0
    error_message = "logs.types for ${var.engine} takes ${var.engine == "aurora-mysql" ? "audit, error, general, slowquery, instance and iam-db-auth-error" : "postgresql, instance and iam-db-auth-error"}, at least one. Got ${jsonencode(var.logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be a value that CloudWatch Logs takes, such as 0, 1, 3, 7, 14, 30, 90 or 365. Got ${var.logs.retention_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections, deadlocks and local_storage exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["capacity", "connections", "cpu", "deadlocks", "global_lag", "local_storage", "memory", "reader_lag", "transaction_ids", "volume_space"])) == 0
    error_message = "alarms.disabled and thresholds take capacity, connections, cpu, deadlocks, global_lag, local_storage, memory, reader_lag, transaction_ids and volume_space. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["capacity", "cpu"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for capacity and cpu, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition = alltrue([
      for key, works in {
        capacity        = local.has_serverless || var.limitless != null
        connections     = var.limitless == null
        deadlocks       = var.limitless == null
        local_storage   = var.limitless == null
        global_lag      = var.global != null
        transaction_ids = var.engine == "aurora-postgresql"
        volume_space    = var.engine == "aurora-mysql"
      } : works || !contains(keys(var.alarms.thresholds), key)
    ])
    error_message = "alarms.thresholds: capacity needs a db.serverless instance or limitless; connections, deadlocks and local_storage do not work with limitless; global_lag needs global, transaction_ids needs aurora-postgresql and volume_space needs aurora-mysql. Got ${join(", ", keys(var.alarms.thresholds))}."
  }
}

variable "alerts" {
  description = "Messages about the cluster and its instances to an SNS topic, by your own label, off by default. events: availability, deletion, failover, failure, low_storage (these five by default), configuration_change, maintenance and recovery. enabled = false pauses it. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["availability", "deletion", "failover", "failure", "low_storage"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-aurora-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-aurora-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["availability", "configuration_change", "deletion", "failover", "failure", "low_storage", "maintenance", "recovery"])) == 0, false)])
    error_message = "alerts[*].events takes availability, configuration_change, deletion, failover, failure, low_storage, maintenance and recovery, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
