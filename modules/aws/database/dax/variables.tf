variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter or digit and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change makes a new cluster."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change makes a new cluster."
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
  description = "Own name of the cluster, for when <application>-<environment>-<name> is longer than the 20 characters that AWS allows. It is part of the endpoint and of public certificate logs, so never write a secret or customer name in it. A change makes a new cluster."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")) <= 20
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" has ${length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}"))} characters. AWS allows at most 20. Set cluster_name to a shorter name, such as \"shop-prod-orders\"."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }
}

variable "tags" {
  description = "Additional tags of the cluster, the role and the alarms. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "description" {
  description = "Text about the cluster, at most 255 characters. Not encrypted."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : length(var.description) >= 1 && length(var.description) <= 255
    error_message = "description must be 1 to 255 characters. Got ${length(coalesce(var.description, "-"))}."
  }
}

variable "node_type" {
  description = "Size of every node: dax.r7i.* or dax.r5.* (large to 24xlarge) for steady traffic, dax.t3.small or dax.t3.medium for tests and small apps. A change makes a new, empty cluster."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^dax\\.((r7i|r5)\\.(large|xlarge|2xlarge|4xlarge|8xlarge|12xlarge|16xlarge|24xlarge)|t3\\.(small|medium))$", var.node_type))
    error_message = "node_type must be dax.r7i or dax.r5 with large, xlarge, 2xlarge, 4xlarge, 8xlarge, 12xlarge, 16xlarge or 24xlarge, or dax.t3.small or dax.t3.medium. The older r3, r4 and t2 are refused. Got \"${var.node_type}\"."
  }
}

variable "node_count" {
  description = "Number of nodes, 1 to 11: one for writes, the others for reads. 1 by default: when this node or its zone fails, the cache is gone until AWS has a new node. For high availability set 3, in three zones, as AWS asks for in production. You pay for each node for every hour, also without traffic. Can change at any time."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 11 && floor(var.node_count) == var.node_count
    error_message = "node_count must be a whole number from 1 to 11. Got ${var.node_count}."
  }
}

variable "subnet_ids" {
  description = "Private subnets for the nodes, all in one VPC. AWS spreads the nodes over their zones: give three zones for three nodes. At least two subnets with more than one node. A change of the VPC needs a new cluster."
  type        = list(string)
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = length(var.subnet_ids) >= 1 && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids needs 1 to 20 different subnets. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = var.node_count == 1 || length(var.subnet_ids) >= 2
    error_message = "subnet_ids needs at least two subnets in different zones when node_count is more than 1. Got ${length(var.subnet_ids)} with node_count ${var.node_count}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the nodes. They must allow TCP port 9111 from the apps. The module opens nothing itself."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && alltrue([for group in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", group))])
    error_message = "security_group_ids needs at least one security group ID. Without one, AWS takes the default group of the VPC. Got ${jsonencode(var.security_group_ids)}."
  }

  validation {
    condition     = length(distinct(var.security_group_ids)) == length(var.security_group_ids)
    error_message = "security_group_ids must not name a group twice. Got ${jsonencode(var.security_group_ids)}."
  }
}

variable "tables" {
  description = "DynamoDB tables that the cluster may use, by a label of yours. arn: a table in the same account and Region. access: read (default) or read_write. indexes: names of the indexes that apps query. kms_key_arn: the KMS key of the table, if it has one of yours. Required, except with role. Everybody who may use the cluster can reach all these tables."
  type = map(object({
    arn         = string
    access      = optional(string, "read")
    indexes     = optional(set(string), [])
    kms_key_arn = optional(string, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = (var.role == null) == (length(var.tables) > 0) && length(var.tables) <= 500
    error_message = "tables needs 1 to 500 entries, and none with role, because your own role decides then. Got ${length(var.tables)} tables and ${var.role == null ? "no role" : "a role"}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(can(regex("^arn:aws[a-z-]*:dynamodb:[a-z0-9-]+:[0-9]{12}:table/[A-Za-z0-9_.-]{3,255}$", table.arn)), false)])
    error_message = "tables[*].arn must be the ARN of a table, without an index or stream. Got ${jsonencode({ for label, table in var.tables : label => try(table.arn, null) })}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(contains(["read", "read_write"], table.access), false)])
    error_message = "tables[*].access must be read or read_write. Got ${jsonencode({ for label, table in var.tables : label => try(table.access, null) })}."
  }

  validation {
    condition     = alltrue(flatten([for table in values(var.tables) : [for index in try(table.indexes, []) : can(regex("^[A-Za-z0-9_.-]{3,255}$", index))]]))
    error_message = "tables[*].indexes must be names of indexes: 3 to 255 letters, digits and _ . -, without *. Got ${jsonencode({ for label, table in var.tables : label => try(table.indexes, null) })}."
  }

  validation {
    condition     = alltrue([for table in values(var.tables) : try(table.kms_key_arn, null) == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", table.kms_key_arn))])
    error_message = "tables[*].kms_key_arn must be the ARN of a KMS key, not an alias. Got ${jsonencode({ for label, table in var.tables : label => try(table.kms_key_arn, null) })}."
  }

  validation {
    condition     = length(distinct([for table in values(var.tables) : try(table.arn, null)])) == length(var.tables)
    error_message = "tables must not name a table twice, or the wider access would count without a word. Got ${join(", ", [for table in values(var.tables) : try(table.arn, "null")])}."
  }
}

variable "role" {
  description = "Your own role for the cluster, as { arn }. It must trust dax.amazonaws.com and allow the tables. By default the module makes one with rights only for tables. Setting or removing it makes a new cluster."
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

variable "item_ttl_seconds" {
  description = "How long a single item stays in the cache, from GetItem and BatchGetItem. 0.5 is half a second. 0 keeps it until it is written through DAX or the memory is full. A change needs no restart and counts for items cached after it."
  type        = number
  default     = 300
  nullable    = false

  validation {
    condition     = var.item_ttl_seconds >= 0 && floor(var.item_ttl_seconds * 1000) == var.item_ttl_seconds * 1000
    error_message = "item_ttl_seconds must be 0 or more, with at most three decimals, because AWS counts in milliseconds. Got ${var.item_ttl_seconds}."
  }
}

variable "query_ttl_seconds" {
  description = "How long the result of a Query or Scan stays in the cache. A write does not refresh it, so this is how old a result can be. 0 turns off the cache for queries. A change needs no restart and counts for results cached after it."
  type        = number
  default     = 300
  nullable    = false

  validation {
    condition     = var.query_ttl_seconds >= 0 && floor(var.query_ttl_seconds * 1000) == var.query_ttl_seconds * 1000
    error_message = "query_ttl_seconds must be 0 or more, with at most three decimals, because AWS counts in milliseconds. Got ${var.query_ttl_seconds}."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. AWS then replaces one node after the other. By default AWS picks an hour. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition     = var.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window))
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }

  validation {
    condition = var.maintenance_window == null ? true : try(alltrue([
      for minutes in [(
        index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 10, 3)) * 1440
        -index(["mon", "tue", "wed", "thu", "fri", "sat", "sun"], substr(var.maintenance_window, 0, 3)) * 1440
        + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2))
        -tonumber(substr(var.maintenance_window, 4, 2)) * 60 - tonumber(substr(var.maintenance_window, 7, 2))
        + 10080
      ) % 10080] : minutes >= 60 && minutes <= 1440
    ]), true)
    error_message = "maintenance_window must be 1 to 24 hours long. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections, errors, evicted_bytes and hit_rate exist only with an entry in thresholds, because only you know what is normal. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["connections", "cpu", "errors", "evicted_bytes", "faults", "hit_rate", "memory", "network_in", "network_out", "surplus_credits", "throttled"])) == 0
    error_message = "alarms.disabled and thresholds take connections, cpu, errors, evicted_bytes, faults, hit_rate, memory, network_in, network_out, surplus_credits and throttled. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["cpu", "hit_rate", "memory", "network_in", "network_out"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for cpu, hit_rate, memory, network_in and network_out, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = !contains(keys(var.alarms.thresholds), "surplus_credits") || startswith(var.node_type, "dax.t3.")
    error_message = "alarms.thresholds.surplus_credits works only with dax.t3 nodes. Got node_type \"${var.node_type}\"."
  }
}
