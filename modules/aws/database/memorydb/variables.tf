variable "application" {
  description = "First part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change stops the plan, unless cluster_name is set."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.application))
    error_message = "application must start with a lowercase letter and have only lowercase letters, digits and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change stops the plan, unless cluster_name is set."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. Lowercase letters, digits and -. A change stops the plan, unless cluster_name is set."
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
  description = "Own name of the cluster, for when <application>-<environment>-<name> is longer than the 40 characters that AWS allows. It is part of the endpoint and of public certificate logs, so never write a secret or customer name in it. A change stops the plan."
  type        = string
  default     = null

  validation {
    condition     = length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")) <= 40
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" has ${length(coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}"))} characters. AWS allows at most 40. Set cluster_name to a shorter name, such as \"shop-prod-orders\"."
  }

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")))
    error_message = "The cluster name \"${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }
}

variable "tags" {
  description = "Additional tags of everything that the module makes. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "engine" {
  description = "Engine: valkey (default) or redis. redis can change to valkey in place, together with engine_version. AWS cannot go back."
  type        = string
  default     = "valkey"
  nullable    = false

  validation {
    condition     = contains(["redis", "valkey"], var.engine)
    error_message = "engine must be valkey or redis. Got \"${var.engine}\"."
  }
}

variable "engine_version" {
  description = "Version of the engine: 7.2 or later for valkey (AWS has 7.2 and 7.3), 7.0 or later for redis (7.0 and 7.1). A higher one is an upgrade in place, a lower one is refused by AWS. AWS installs patches itself, but never a new version. In a call with global.id it changes nothing: the call with global.create decides for all Regions."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex(var.engine == "redis" ? "^7\\.[0-9]$" : "^7\\.[2-9]$", var.engine_version))
    error_message = "engine_version must be 7.2 or later with valkey and 7.0 or later with redis, as 7.x. Redis OSS 6.2 is refused, because it has no IAM login. Got \"${var.engine_version}\" with engine \"${var.engine}\"."
  }
}

variable "node_type" {
  description = "Size of every node: db.r7g.* or db.r6g.* (large to 16xlarge), db.r6gd.* (xlarge to 8xlarge) with data tiering, db.t4g.small or db.t4g.medium for tests and small apps. A change is made in place, but to or from db.r6gd stops the plan. With global: db.r7g.xlarge or larger, and a change needs an AWS CLI command first, see the README."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^db\\.(r[67]g\\.(large|xlarge|2xlarge|4xlarge|8xlarge|12xlarge|16xlarge)|r6gd\\.(xlarge|2xlarge|4xlarge|8xlarge)|t4g\\.(small|medium))$", var.node_type))
    error_message = "node_type must be db.r7g or db.r6g with large, xlarge, 2xlarge, 4xlarge, 8xlarge, 12xlarge or 16xlarge, db.r6gd with xlarge, 2xlarge, 4xlarge or 8xlarge, or db.t4g.small or db.t4g.medium. Got \"${var.node_type}\"."
  }
}

variable "shards" {
  description = "Number of shards, 1 by default. Each shard has a part of the data, so more shards give more memory and more writes. Can change while the cluster runs. AWS allows 90 nodes in a cluster before you ask for more. In a call with global.id it counts only for the start: the call with global.create changes it for all Regions."
  type        = number
  default     = 1
  nullable    = false

  validation {
    condition     = var.shards >= 1 && floor(var.shards) == var.shards && var.shards * (var.replicas + 1) <= 500
    error_message = "shards must be a whole number from 1, and shards * (replicas + 1) at most 500 nodes. Got shards ${var.shards} and replicas ${var.replicas}."
  }
}

variable "replicas" {
  description = "Copies of each shard in other zones, 0 to 5. They answer reads and take over when the primary fails. 0 by default: when the only node of a shard fails, no data is lost, but the shard takes no writes until AWS has a new node. For high availability set 1 or more, with subnets in two or more zones. You pay for every node and hour."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = var.replicas >= 0 && var.replicas <= 5 && floor(var.replicas) == var.replicas
    error_message = "replicas must be a whole number from 0 to 5. Got ${var.replicas}."
  }
}

variable "subnet_ids" {
  description = "Private subnets for the nodes, all in one VPC and in zones that MemoryDB supports. At least two in different zones with replicas. A change of the VPC needs a new cluster."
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
    condition     = var.replicas == 0 || length(var.subnet_ids) >= 2
    error_message = "subnet_ids needs at least two subnets in different zones when replicas is more than 0. Got ${length(var.subnet_ids)} with replicas ${var.replicas}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the nodes. They must allow TCP port 6379 from the apps. The module opens nothing itself."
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

variable "network_type" {
  description = "Addresses of the nodes: ipv4 (default), ipv6 or dual_stack. The subnets must fit. A change stops the plan."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["dual_stack", "ipv4", "ipv6"], var.network_type)
    error_message = "network_type must be ipv4, ipv6 or dual_stack. Got \"${var.network_type}\"."
  }
}

variable "users" {
  description = "Users with IAM login, by a label of yours. There are no passwords. access_string: what the user may do, such as \"on ~orders:* resetchannels -@all +@read +@write +@connection -@dangerous +cluster|slots +cluster|shards +info\"; the README explains it. The name for the login is <cluster name>-<label>, at most 40 characters. At least one user, except with existing_users or open_access."
  type = map(object({
    access_string = string
  }))
  default  = {}
  nullable = false

  validation {
    condition     = var.open_access ? length(var.users) == 0 && length(var.existing_users) == 0 : length(var.users) + length(var.existing_users) >= 1 && length(var.users) + length(var.existing_users) <= 100
    error_message = "users and existing_users need 1 to 100 names together, or nobody can log in. With open_access both must be empty, because everybody can log in then. Got ${length(var.users)} users, ${length(var.existing_users)} existing_users and open_access ${var.open_access}."
  }

  validation {
    condition     = alltrue([for label in keys(var.users) : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length("${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-${label}") <= 40])
    error_message = "users: a label has only lowercase letters, digits and single -, and the login name <cluster name>-<label> has at most 40 characters. Use a shorter label or cluster_name. Got ${join(", ", [for label in keys(var.users) : "${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-${label}"])}."
  }

  validation {
    condition     = alltrue([for user in values(var.users) : try(can(regex("^(on|off)( [^ ]+)*$", user.access_string)) && !can(regex("( |^)([<>#!][^ ]*|nopass|resetpass|reset)( |$)", user.access_string)), false)])
    error_message = "users[*].access_string must start with \"on \" (or \"off\" for a user that is blocked), with one space between the rules, and must not have a password, nopass, resetpass or reset. Got ${jsonencode({ for label, user in var.users : label => try(user.access_string, null) })}."
  }

  validation {
    condition     = length(setintersection([for label in keys(var.users) : "${coalesce(var.cluster_name, "${var.application}-${var.environment}-${var.name}")}-${label}"], var.existing_users)) == 0
    error_message = "users and existing_users must not have the same name twice."
  }
}

variable "existing_users" {
  description = "Names of MemoryDB users that you made by hand, for example with a password. They must be in the same account and Region. The module only adds them to the access list. It never knows a password."
  type        = set(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for name in var.existing_users : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", name)) && length(name) <= 40])
    error_message = "existing_users must be names of users: lowercase letters, digits and single -, at most 40 characters. Got ${jsonencode(var.existing_users)}."
  }

  validation {
    condition     = !contains(var.existing_users, "default")
    error_message = "existing_users must not have default: AWS allows this user only in its open access list. Use open_access if everybody in the network may do everything."
  }
}

variable "open_access" {
  description = "true lets everybody who reaches the port read, change and delete all data, without a login (access list open-access of AWS). false by default. TLS stays on."
  type        = bool
  default     = false
  nullable    = false
}

variable "parameters" {
  description = "Settings of the engine, such as { maxmemory-policy = \"allkeys-lru\" }. Without any, the cluster has the defaults of AWS. They work at once, without a restart. search-enabled = \"yes\" turns on vector search, only for a new cluster. Not with global, where AWS allows only its defaults."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for name, value in var.parameters : can(regex("^[a-z][a-z0-9-]*$", name)) && value != null && try(trimspace(value) != "", false)])
    error_message = "parameters need names with lowercase letters, digits and -, and a value that is not empty. Leave a parameter out for its default. Got ${jsonencode(var.parameters)}."
  }

  validation {
    condition     = length(var.parameters) == 0 || var.global == null
    error_message = "parameters do not work with global: a multi-Region cluster has only the default parameters of AWS. Got ${join(", ", keys(var.parameters))}."
  }

  validation {
    condition     = contains(["no", "yes"], lookup(var.parameters, "search-enabled", "no"))
    error_message = "parameters: search-enabled must be yes or no. Got \"${lookup(var.parameters, "search-enabled", "no")}\"."
  }

  validation {
    condition     = lookup(var.parameters, "search-enabled", "no") != "yes" || var.shards == 1 && !startswith(var.node_type, "db.r6gd.") && var.engine_version != "7.0"
    error_message = "parameters: vector search (search-enabled) needs shards = 1, a node_type without data tiering, and at least version 7.1. Got shards ${var.shards}, ${var.node_type} and ${var.engine_version}."
  }

  validation {
    condition     = !startswith(var.node_type, "db.r6gd.") || contains(["allkeys-lru", "noeviction", "volatile-lru"], lookup(var.parameters, "maxmemory-policy", "noeviction"))
    error_message = "parameters: with db.r6gd nodes, maxmemory-policy must be allkeys-lru, volatile-lru or noeviction. Got \"${lookup(var.parameters, "maxmemory-policy", "noeviction")}\"."
  }
}

variable "encryption" {
  description = "Encryption at rest: customer_key (default) uses kms_key_arn, aws_key uses the key of the service. MemoryDB always encrypts. A change stops the plan."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["aws_key", "customer_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key in this Region. Required while encryption is customer_key. Create it with security/kms and pass its arn. Snapshots use it too, so keep the key as long as you need them. A change stops the plan."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an ID or an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "backup_retention_days" {
  description = "How many days AWS keeps the snapshot of each day, 0 to 35. 7 by default, 0 turns the daily snapshots off. AWS deletes them together with the cluster."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = var.backup_retention_days >= 0 && var.backup_retention_days <= 35 && floor(var.backup_retention_days) == var.backup_retention_days
    error_message = "backup_retention_days must be a whole number from 0 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Time of day for the daily snapshot in UTC, at least one hour, such as 01:00-02:00. By default AWS picks it. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition     = var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window))
    error_message = "backup_window must look like 01:00-02:00, in UTC. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition = var.backup_window == null ? true : try(alltrue([
      for minutes in [(
        tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
        -tonumber(substr(var.backup_window, 0, 2)) * 60 - tonumber(substr(var.backup_window, 3, 2))
        + 1440
      ) % 1440] : minutes >= 60
    ]), true)
    error_message = "backup_window must be at least one hour long. Got \"${coalesce(var.backup_window, "null")}\"."
  }
}

variable "final_snapshot" {
  description = "true (default) makes a last snapshot when the cluster is deleted, with the name <cluster name>-final-<8 characters>. MemoryDB has no deletion protection, so this snapshot is what saves the data. Nobody deletes it for you, and its storage costs money. Apply a change before you delete the cluster."
  type        = bool
  default     = true
  nullable    = false
}

variable "restore" {
  description = "Fills a new cluster with data: snapshot_name is a MemoryDB snapshot in this account and Region, s3_arns are ARNs of .rdb files in S3. Exactly one of them. Counts only when the cluster is made, later changes are ignored."
  type = object({
    snapshot_name = optional(string, null)
    s3_arns       = optional(list(string), null)
  })
  default = null

  validation {
    condition     = var.restore == null ? true : (var.restore.snapshot_name != null) != (var.restore.s3_arns != null)
    error_message = "restore needs exactly one of snapshot_name and s3_arns."
  }

  validation {
    condition     = try(var.restore.snapshot_name, null) == null ? true : can(regex("^[A-Za-z0-9.:-]{1,255}$", var.restore.snapshot_name))
    error_message = "restore.snapshot_name must be the name of a snapshot, not an ARN: at most 255 letters, digits and . : -. Got \"${try(coalesce(var.restore.snapshot_name), "null")}\"."
  }

  validation {
    condition     = try(var.restore.s3_arns, null) == null ? true : length(var.restore.s3_arns) >= 1 && alltrue([for arn in var.restore.s3_arns : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]/[^,*]+$", arn))])
    error_message = "restore.s3_arns must be ARNs of files in S3, such as arn:aws:s3:::my-bucket/orders.rdb, without , or *. Got ${jsonencode(try(var.restore.s3_arns, null))}."
  }

  validation {
    condition     = var.restore == null || try(var.global.create, true)
    error_message = "restore does not fit a call with global.id: this cluster gets its data from the other Regions. Set restore in the call with global.create."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, 1 to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks an hour. Removing it later keeps the last window."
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

variable "global" {
  description = "One cluster over several Regions, where each Region reads and writes. null (default): a cluster in one Region. create = true: this call makes the multi-Region cluster and its first Region. id: this call adds its Region; pass the output global_id of the first call. The multi-Region cluster has the name of the cluster of the first call, with letters from AWS in front. Needs valkey 7.3 and db.r7g.xlarge or larger. Setting or removing it later stops the plan."
  type = object({
    create = optional(bool, false)
    id     = optional(string, null)
  })
  default = null

  validation {
    condition     = var.global == null ? true : var.global.create == (var.global.id == null)
    error_message = "global needs exactly one of create = true, for the first Region, and id, for every other Region."
  }

  validation {
    condition     = try(var.global.id, null) == null ? true : can(regex("^[a-z0-9]+-[a-z0-9-]+$", var.global.id))
    error_message = "global.id must be the name of the multi-Region cluster with the letters that AWS puts in front, such as ldgnf-shop-prod-orders. Got \"${try(coalesce(var.global.id), "null")}\"."
  }

  validation {
    condition     = var.global == null || var.engine == "valkey" && var.engine_version != "7.2" && can(regex("^db\\.r7g\\.([0-9]*xlarge)$", var.node_type))
    error_message = "global needs engine valkey with version 7.3 or higher, and db.r7g.xlarge or larger. Got ${var.engine} ${var.engine_version} on ${var.node_type}."
  }
}

variable "notification_topic_arn" {
  description = "SNS topic for messages of MemoryDB itself, such as a failover, a node that is replaced or a snapshot that failed. All messages, without a filter. It must be a standard topic of this account and Region WITHOUT encryption: AWS does not support an encrypted one here. Off by default."
  type        = string
  default     = null

  validation {
    condition     = var.notification_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", var.notification_topic_arn))
    error_message = "notification_topic_arn must be the ARN of a standard SNS topic. Got \"${coalesce(var.notification_topic_arn, "null")}\"."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. connections and evictions exist only with an entry in thresholds, because only you know what is normal, and so does cpu on nodes with 4 or more CPUs. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), ["connections", "cpu", "denied_commands", "denied_keys", "engine_cpu", "evictions", "free_memory", "global_lag", "login_failures", "memory", "replica_lag", "write_throughput"])) == 0
    error_message = "alarms.disabled and thresholds take connections, cpu, denied_commands, denied_keys, engine_cpu, evictions, free_memory, global_lag, login_failures, memory, replica_lag and write_throughput. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !contains(["cpu", "engine_cpu", "memory"], key)), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for cpu, engine_cpu and memory, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = (!contains(keys(var.alarms.thresholds), "global_lag") || var.global != null) && (!contains(keys(var.alarms.thresholds), "replica_lag") || var.replicas > 0)
    error_message = "alarms.thresholds.global_lag works only with global, and replica_lag only with replicas. Got ${join(", ", keys(var.alarms.thresholds))} with replicas ${var.replicas}."
  }
}

variable "alerts" {
  description = "Messages about changes of this cluster to an SNS topic, by your own label, off by default. events: deleted, access_changed (users and access list) and changed (all other settings, also by Terraform); default all but changed. enabled = false pauses it. They need a CloudTrail trail in this Region. The topic and its key must allow events.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["access_changed", "deleted"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z][a-z0-9-]*$", label)) && length("${var.application}-${var.environment}-${var.name}-memorydb-${label}") <= 64])
    error_message = "alerts must not be null, labels start with a lowercase letter and have only lowercase letters, digits and -, and <application>-<environment>-<name>-memorydb-<label> is at most 64 characters. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, ["access_changed", "changed", "deleted"])) == 0, false)])
    error_message = "alerts[*].events takes access_changed, changed and deleted, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}
