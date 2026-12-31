variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Starts with a lowercase letter, then lowercase letters, digits and -. A change gives the keyspace another name, which would delete all tables, so the plan stops: keep the old name with keyspace_name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change gives the keyspace another name, which would delete all tables, so the plan stops: keep the old name with keyspace_name."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change gives the keyspace another name, which would delete all tables, so the plan stops: keep the old name with keyspace_name."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]*[a-z0-9]$", var.name))
    error_message = "name must end with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "The name <application>-<environment>-<name> must be at most 90 characters, because it is also part of other names. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags of the keyspace, the tables, the scaling, the alarms and the alert rules. At most 46. Keyspaces does not take empty values. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/-]{1,256}$", value))])
    error_message = "tags keys must be 1 to 128 and values 1 to 256 letters, digits, spaces and + = . _ : / -. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/-]{1,128}$", key)) && can(regex("^[a-zA-Z0-9 +=._:/-]{1,256}$", value)))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "keyspace_name" {
  description = "Own name of the keyspace in place of <application>_<environment>_<name>, where each - is a _. Starts with a lowercase letter, then lowercase letters, digits and _, at most 48 characters. A change would delete all tables, so the plan stops."
  type        = string
  default     = null

  validation {
    condition     = var.keyspace_name == null || can(regex("^[a-z][a-z0-9_]{0,47}$", var.keyspace_name))
    error_message = "keyspace_name must start with a lowercase letter and have at most 48 lowercase letters, digits and _. Got \"${coalesce(var.keyspace_name, "null")}\"."
  }

  validation {
    condition     = var.keyspace_name != null || length("${var.application}_${var.environment}_${var.name}") <= 48
    error_message = "The keyspace name <application>_<environment>_<name> has ${length("${var.application}_${var.environment}_${var.name}")} characters. AWS allows 48. Set a shorter keyspace_name."
  }

  validation {
    condition     = !startswith(coalesce(var.keyspace_name, var.application), "system")
    error_message = "The keyspace name must not start with system: every client may read keyspaces with that start. Got \"${coalesce(var.keyspace_name, var.application)}\"."
  }
}

variable "create_keyspace" {
  description = "true creates the keyspace. false adds the tables to a keyspace that another call owns: set keyspace_name, and the same replica_regions as there, or the plan stops. A change from true to false DELETES the keyspace and all its tables."
  type        = bool
  default     = true
  nullable    = false

  validation {
    condition     = var.create_keyspace || var.keyspace_name != null
    error_message = "create_keyspace is false, so keyspace_name must name the keyspace that exists already."
  }
}

variable "replica_regions" {
  description = "Other Regions with a full copy of the keyspace, at most 5. Every copy can be read and written. Needs encryption aws_key and tables without capacity. Terraform cannot change it later: the plan stops, see Copies in other Regions in the README. AWS cannot remove a Region."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for region in var.replica_regions : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", region))]) && length(var.replica_regions) <= 5
    error_message = "replica_regions takes at most 5 Regions such as eu-west-1. Got ${jsonencode(var.replica_regions)}."
  }

  validation {
    condition     = length(var.replica_regions) == 0 || var.encryption == "aws_key"
    error_message = "replica_regions needs encryption \"aws_key\": AWS does not support customer managed keys for tables with copies in other Regions. Got \"${var.encryption}\"."
  }

  validation {
    condition     = length(var.replica_regions) == 0 || alltrue([for table in values(var.tables) : try(table.capacity, null) == null])
    error_message = "replica_regions needs tables without capacity: the Terraform provider cannot send provisioned capacity for tables with copies. Tables with capacity: ${join(", ", [for name, table in var.tables : name if try(table.capacity, null) != null])}."
  }
}

variable "encryption" {
  description = "Encryption of the tables: customer_key uses kms_key_arn, aws_key uses the key that AWS owns, at no cost. replica_regions works only with aws_key. AWS always encrypts, so there is no off."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. A change works in place. If the key is disabled for 7 days, AWS DELETES the tables."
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

variable "types" {
  description = "User-defined types of the keyspace, by name: field name to type, such as address = { street = \"text\", city = \"text\" }. A column uses it as address or frozen<address>. A field can use another type of this map as frozen<address>, one level deep, and collections such as list<frozen<address>>. Only a type without _ in its name fits a column. A change of the fields deletes the type and makes it again, which AWS refuses while a table or type uses it."
  type        = map(map(string))
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name in keys(var.types) : can(regex("^[a-z][a-z0-9_]{0,47}$", name)) && !can(regex("^(varchar|list|set|map|tuple|frozen|${local.simple_type})$", name))])
    error_message = "types names must start with a lowercase letter, have at most 48 lowercase letters, digits and _, and not be a type of Cassandra such as text or list. Invalid: ${join(", ", [for name in keys(var.types) : name if !can(regex("^[a-z][a-z0-9_]{0,47}$", name)) || can(regex("^(varchar|list|set|map|tuple|frozen|${local.simple_type})$", name))])}."
  }

  validation {
    condition     = alltrue([for fields in values(var.types) : try(length(fields) > 0 && alltrue([for field in keys(fields) : can(regex("^[a-z][a-z0-9_]{0,127}$", field))]), false)])
    error_message = "types[*] need at least one field, and field names must start with a lowercase letter and have at most 128 lowercase letters, digits and _. Invalid: ${join(", ", [for name, fields in var.types : name if !try(length(fields) > 0 && alltrue([for field in keys(fields) : can(regex("^[a-z][a-z0-9_]{0,127}$", field))]), false)])}."
  }

  validation {
    condition     = length([for name, fields in var.types : name if !try(alltrue([for type in values(fields) : can(regex(local.field_type_pattern, type)) && length(setsubtract(flatten(regexall("frozen<([a-z0-9_]+)>", type)), keys(var.types))) == 0]), false)]) == 0
    error_message = "types[*] fields take the types of a column without counter, frozen<type> of another type in this map, and list, set or map of them. What is inside a collection must be frozen. Invalid: ${join(", ", [for name, fields in var.types : name if !try(alltrue([for type in values(fields) : can(regex(local.field_type_pattern, type)) && length(setsubtract(flatten(regexall("frozen<([a-z0-9_]+)>", type)), keys(var.types))) == 0]), false)])}."
  }

  validation {
    condition     = length([for name, fields in var.types : name if !try(alltrue([for other in flatten([for type in values(fields) : regexall("frozen<([a-z0-9_]+)>", type)]) : length(flatten([for type in values(var.types[other]) : regexall("frozen<([a-z0-9_]+)>", type)])) == 0]), true)]) == 0
    error_message = "types can use another type only one level deep: a type that others use must have no other type inside. Invalid: ${join(", ", [for name, fields in var.types : name if !try(alltrue([for other in flatten([for type in values(fields) : regexall("frozen<([a-z0-9_]+)>", type)]) : length(flatten([for type in values(var.types[other]) : regexall("frozen<([a-z0-9_]+)>", type)])) == 0]), true)])}."
  }
}

variable "tables" {
  description = "Tables by name (lowercase letters, digits and _). A removed or renamed table is DELETED. For a new column the plan stops and shows the AWS CLI command that adds it. Keys, static_columns, column types and removed columns cannot change in AWS, so the plan stops. client_side_timestamps cannot be turned off again. ttl cannot be turned off again. Fields: columns (name to type), partition_key, clustering_key (list of { name, order }), static_columns, ttl ({ default_seconds }), client_side_timestamps, point_in_time_recovery, capacity ({ read, write }, each { min, max, target_percent }; without it you pay for each request). See Tables in the README."
  type = map(object({
    columns                = map(string)
    partition_key          = list(string)
    clustering_key         = optional(list(object({ name = string, order = optional(string, "ASC") })), [])
    static_columns         = optional(set(string), [])
    ttl                    = optional(object({ default_seconds = optional(number) }))
    client_side_timestamps = optional(bool, false)
    point_in_time_recovery = optional(bool, true)
    capacity = optional(object({
      read = object({
        min                         = number
        max                         = number
        target_percent              = optional(number, 70)
        wait_after_adding_seconds   = optional(number, null)
        wait_after_removing_seconds = optional(number, null)
        schedules = optional(map(object({
          expression = string
          timezone   = optional(string, "UTC")
          min        = number
          max        = number
          start      = optional(string, null)
          end        = optional(string, null)
        })), {})
      })
      write = object({
        min                         = number
        max                         = number
        target_percent              = optional(number, 70)
        wait_after_adding_seconds   = optional(number, null)
        wait_after_removing_seconds = optional(number, null)
        schedules = optional(map(object({
          expression = string
          timezone   = optional(string, "UTC")
          min        = number
          max        = number
          start      = optional(string, null)
          end        = optional(string, null)
        })), {})
      })
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, table in var.tables : table != null && can(regex("^[a-z][a-z0-9_]{0,47}$", name))])
    error_message = "tables must not be null, and names must start with a lowercase letter and have at most 48 lowercase letters, digits and _. Invalid: ${join(", ", [for name, table in var.tables : name if !(table != null && can(regex("^[a-z][a-z0-9_]{0,47}$", name)))])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(alltrue([for column in keys(table.columns) : can(regex("^[a-z0-9_]{1,48}$", column))]), false)])
    error_message = "tables[*].columns names must be 1 to 48 lowercase letters, digits and _. Tables with an invalid name: ${join(", ", [for name, table in var.tables : name if !try(alltrue([for column in keys(table.columns) : can(regex("^[a-z0-9_]{1,48}$", column))]), false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(alltrue([for type in values(table.columns) : can(regex(local.column_type_pattern, type))]), false)])
    error_message = "tables[*].columns types must be ascii, bigint, blob, boolean, counter, date, decimal, double, float, inet, int, smallint, text, time, timestamp, timeuuid, tinyint, uuid or varint, or list<type>, set<type> or map<type, type> of them, or a name of types without _, also as frozen<name>. Use text for varchar. The provider takes no deeper types. Tables with an invalid type: ${join(", ", [for name, table in var.tables : name if !try(alltrue([for type in values(table.columns) : can(regex(local.column_type_pattern, type))]), false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(length(table.partition_key) > 0 && length(distinct(concat(table.partition_key, table.clustering_key[*].name))) == length(table.partition_key) + length(table.clustering_key) && length(setsubtract(concat(table.partition_key, table.clustering_key[*].name), keys(table.columns))) == 0, false)])
    error_message = "tables[*] need at least one column in partition_key, each key column once in partition_key or clustering_key, and each one in columns. Invalid tables: ${join(", ", [for name, table in var.tables : name if !try(length(table.partition_key) > 0 && length(distinct(concat(table.partition_key, table.clustering_key[*].name))) == length(table.partition_key) + length(table.clustering_key) && length(setsubtract(concat(table.partition_key, table.clustering_key[*].name), keys(table.columns))) == 0, false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(alltrue([for column in table.clustering_key : contains(["ASC", "DESC"], column.order)]), false)])
    error_message = "tables[*].clustering_key[*].order must be ASC or DESC. Invalid tables: ${join(", ", [for name, table in var.tables : name if !try(alltrue([for column in table.clustering_key : contains(["ASC", "DESC"], column.order)]), false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(alltrue([for column in concat(table.partition_key, table.clustering_key[*].name) : !can(regex("^(counter$|list<|set<|map<|frozen<|${local.own_column_type}$)", lookup(table.columns, column, "")))]), false)])
    error_message = "tables[*] key columns must not be of type counter, list, set or map, or a type of types. Invalid tables: ${join(", ", [for name, table in var.tables : name if !try(alltrue([for column in concat(table.partition_key, table.clustering_key[*].name) : !can(regex("^(counter$|list<|set<|map<|frozen<|${local.own_column_type}$)", lookup(table.columns, column, "")))]), false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(length(distinct([for column, type in table.columns : type == "counter" if !contains(concat(table.partition_key, table.clustering_key[*].name), column)])) <= 1, false)])
    error_message = "tables[*] with a counter must have only counters next to the key columns. Invalid tables: ${join(", ", [for name, table in var.tables : name if !try(length(distinct([for column, type in table.columns : type == "counter" if !contains(concat(table.partition_key, table.clustering_key[*].name), column)])) <= 1, false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(length(table.static_columns) == 0 || (length(table.clustering_key) > 0 && length(setsubtract(table.static_columns, setsubtract(keys(table.columns), concat(table.partition_key, table.clustering_key[*].name)))) == 0), false)])
    error_message = "tables[*].static_columns need a clustering_key, and must be in columns but not in a key. Invalid tables: ${join(", ", [for name, table in var.tables : name if !try(length(table.static_columns) == 0 || (length(table.clustering_key) > 0 && length(setsubtract(table.static_columns, setsubtract(keys(table.columns), concat(table.partition_key, table.clustering_key[*].name)))) == 0), false)])}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(table.ttl.default_seconds, null) == null || try(table.ttl.default_seconds >= 1 && table.ttl.default_seconds <= 630720000 && floor(table.ttl.default_seconds) == table.ttl.default_seconds, false)])
    error_message = "tables[*].ttl.default_seconds must be a whole number from 1 to 630720000 (20 years). Got ${jsonencode({ for name, table in var.tables : name => table.ttl.default_seconds if try(table.ttl.default_seconds, null) != null })}."
  }

  validation {
    condition = alltrue(flatten([
      for table in values(var.tables) : [
        for units in [table.capacity.read, table.capacity.write] : try(units.min >= 1 && units.max >= units.min && floor(units.min) == units.min && floor(units.max) == units.max && units.target_percent >= 20 && units.target_percent <= 90, false)
      ] if try(table.capacity, null) != null
    ]))
    error_message = "tables[*].capacity needs read and write, each with whole numbers min of at least 1 and max not below min, and target_percent from 20 to 90. Got ${jsonencode({ for name, table in var.tables : name => table.capacity if try(table.capacity, null) != null })}."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for scaling in [table.capacity.read, table.capacity.write] : [for label, item in scaling.schedules : try(can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)) && floor(item.min) == item.min && floor(item.max) == item.max && item.min <= item.max && item.min >= 1, false)]] if try(table.capacity, null) != null]))
    error_message = "tables[*].capacity.read.schedules and write.schedules need labels of lowercase letters, digits and single -, expression cron(...), rate(...) or at(...), a timezone such as Europe/Berlin, and whole numbers min and max from 1. Got ${jsonencode({ for name, table in var.tables : name => [table.capacity.read.schedules, table.capacity.write.schedules] if try(table.capacity, null) != null })}."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for scaling in [table.capacity.read, table.capacity.write] : [for item in values(scaling.schedules) : alltrue([for time in [item.start, item.end] : time == null ? true : can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", time)) && can(formatdate("YYYY", time))]) && (item.start == null || item.end == null ? true : try(timecmp(item.start, item.end) < 0, false))]] if try(table.capacity, null) != null]))
    error_message = "tables[*].capacity schedules take start and end in UTC, such as 2027-11-20T00:00:00Z, and start must be before end. Got ${jsonencode({ for name, table in var.tables : name => [table.capacity.read.schedules, table.capacity.write.schedules] if try(table.capacity, null) != null })}."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for scaling in [table.capacity.read, table.capacity.write] : alltrue([for seconds in [scaling.wait_after_adding_seconds, scaling.wait_after_removing_seconds] : seconds == null ? true : seconds >= 0 && seconds <= 86400 && floor(seconds) == seconds])] if try(table.capacity, null) != null]))
    error_message = "tables[*].capacity wait_after_adding_seconds and wait_after_removing_seconds must be whole numbers from 0 to 86400. Got ${jsonencode({ for name, table in var.tables : name => table.capacity if try(table.capacity, null) != null })}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms for each table, off by default: set create = true. Keys: read_throttles, write_throttles, hot_partitions, connection_limit, system_errors, user_errors, read_units, write_units and replication_latency. read_units and write_units have a default only with capacity (90 percent of max), replication_latency only exists with replica_regions. disabled and thresholds take a key for all tables, or <table>_<key> for one."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", keys(local.alarm_catalog))}, or <table>_<key> for one table."
  }

  validation {
    condition     = alltrue([for threshold in values(var.alarms.thresholds) : try(threshold > 0, false)])
    error_message = "alarms.thresholds must be above 0. Got ${jsonencode(var.alarms.thresholds)}."
  }
}

variable "alerts" {
  description = "Messages about changes to an SNS topic, by your own label, off by default. events: table_deleted, table_changed, keyspace_deleted and keyspace_changed; default all. enabled = false pauses it. Needs a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["keyspace_changed", "keyspace_deleted", "table_changed", "table_deleted"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-keyspaces-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-keyspaces-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["keyspace_changed", "keyspace_deleted", "table_changed", "table_deleted"])) == 0, false)])
    error_message = "alerts[*].events takes table_deleted, table_changed, keyspace_deleted and keyspace_changed, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }

  validation {
    condition     = length(var.tables) > 0 || alltrue([for alert in values(var.alerts) : try(length(setintersection(alert.events, ["keyspace_changed", "keyspace_deleted"])) > 0, false)])
    error_message = "alerts[*].events has only table events, but tables is empty."
  }
}
