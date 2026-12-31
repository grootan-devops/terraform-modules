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
  description = "Own name of the cluster, for when <application>-<environment>-<name> is too long. AWS allows 63 characters, and the label of each instance and endpoint is added to it. It is part of the host names. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", coalesce(var.cluster_name, local.rendered_name)))
    error_message = "The cluster name \"${coalesce(var.cluster_name, local.rendered_name)}\" must start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Change application and name, or set cluster_name."
  }

  validation {
    condition     = alltrue([for suffix in concat([""], [for label in concat(keys(var.instances), keys(var.endpoints)) : "-${label}"]) : length("${coalesce(var.cluster_name, local.rendered_name)}${suffix}") <= 63])
    error_message = "AWS allows 63 characters for the name of a cluster, instance or endpoint. The cluster name \"${coalesce(var.cluster_name, local.rendered_name)}\" has ${length(coalesce(var.cluster_name, local.rendered_name))}, and each label in instances and endpoints is added to it. Set cluster_name to a shorter name, or use shorter labels."
  }
}

variable "tags" {
  description = "Additional tags of all resources. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "engine_version" {
  description = "Version of Neptune with all four parts, such as 1.5.0.1. 1.4.8.1 or newer: AWS ends all older ones by 2027-10-27. A higher version starts the upgrade with the apply, with an outage of up to some minutes. AWS installs patches by itself: raise this value to the running version then, see the README."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[0-9]{1,3}(\\.[0-9]{1,3}){3}$", var.engine_version))
    error_message = "engine_version must have four numbers, such as 1.5.0.1. Got \"${var.engine_version}\"."
  }

  validation {
    condition     = try(tonumber(join("", [for part in split(".", var.engine_version) : format("%03d", tonumber(part))])) >= 1004008001, true)
    error_message = "engine_version must be 1.4.8.1 or newer. AWS ends all older versions by 2027-10-27. Got \"${var.engine_version}\"."
  }
}

variable "updates" {
  description = "immediately: change the instances at once, for example a new instance_class, with a short outage of each one; false waits for the maintenance window. Changes of the cluster itself always start at once. auto_minor: AWS installs new minor versions, such as from 1.4.8 to 1.4.9, in the maintenance window, and you raise engine_version after each one; not in a global database. Patches come in any case. allow_major: allows a step to a new major version, such as from 1.4 to 1.5, which AWS refuses without it. All off by default."
  type = object({
    immediately = optional(bool, false)
    auto_minor  = optional(bool, false)
    allow_major = optional(bool, false)
  })
  default  = {}
  nullable = false
}

variable "instance_class" {
  description = "Size of the instances: db.serverless, or a fixed size such as db.r8g.large. db.t3.medium and db.t4g.medium are for tests. You pay for each instance and hour, also without traffic. Serverless is not in every Region."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex(local.instance_class_pattern, var.instance_class))
    error_message = "instance_class must be db.serverless, db.t3.medium, db.t4g.medium, or a size of r5, r5d, r6g, r6gd, r6i, r7g, r7i, r8g, x2g, x2gd, x2iedn or x2iezn, such as db.r8g.large. Got \"${var.instance_class}\"."
  }
}

variable "instances" {
  description = "Instances of the cluster by your own label, 1 to 16. By default one, which writes and reads: when it fails, the database is down until AWS has made a new one. For high availability add a second entry: it goes to another zone, reads, and takes over. AWS decides which one writes. instance_class: another size than the others. promotion_tier: 0 to 15, the lowest takes over first; serverless readers in 0 and 1 (default) keep the size of the writer. {} only with global.id: a copy of the data without any instance."
  type = map(object({
    instance_class = optional(string, null)
    promotion_tier = optional(number, 1)
  }))
  default  = { a = {} }
  nullable = false

  validation {
    condition     = length(var.instances) <= 16 && (length(var.instances) >= 1 || var.global.id != null)
    error_message = "instances needs 1 to 16 entries. Only a cluster that joins with global.id can have none. Got ${length(var.instances)}."
  }

  validation {
    condition     = alltrue([for label, instance in var.instances : instance != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label))])
    error_message = "instances must not be null, and labels have only lowercase letters, digits and single -, not at the start or end. Got ${join(", ", keys(var.instances))}."
  }

  validation {
    condition     = alltrue([for instance in values(var.instances) : try(instance.instance_class, null) == null || can(regex(local.instance_class_pattern, instance.instance_class))])
    error_message = "instances[*].instance_class must be a size as in instance_class, such as db.serverless or db.r8g.large. Got ${jsonencode({ for label, instance in var.instances : label => try(instance.instance_class, null) })}."
  }

  validation {
    condition     = alltrue([for instance in values(var.instances) : try(contains(range(16), instance.promotion_tier), false)])
    error_message = "instances[*].promotion_tier must be a whole number from 0 to 15. Got ${jsonencode({ for label, instance in var.instances : label => try(instance.promotion_tier, null) })}."
  }

  validation {
    condition     = !(var.global.create || var.global.id != null) || !anytrue([for instance in values(var.instances) : startswith(coalesce(try(instance.instance_class, null), var.instance_class), "db.t")])
    error_message = "A global database does not work with db.t3 and db.t4g instances. Got instance_class ${var.instance_class} and ${jsonencode({ for label, instance in var.instances : label => try(instance.instance_class, null) })}."
  }
}

variable "serverless" {
  description = "Smallest and largest size of each serverless instance, in capacity units (NCU) of 2 GiB of memory: min_capacity 1 to 128, max_capacity 2.5 to 128. 1 and 16 when an instance is db.serverless and you set nothing. You pay at least min_capacity for each instance, all the time. When you change back to fixed sizes, leave it here."
  type = object({
    min_capacity = optional(number, 1)
    max_capacity = optional(number, 16)
  })
  default = null

  validation {
    condition     = var.serverless == null ? true : var.serverless.min_capacity >= 1 && var.serverless.max_capacity >= 2.5 && var.serverless.max_capacity <= 128 && var.serverless.min_capacity <= var.serverless.max_capacity
    error_message = "serverless.min_capacity must be at least 1, max_capacity 2.5 to 128, and min_capacity not above max_capacity. Got ${jsonencode(var.serverless)}."
  }
}

variable "reader_auto_scaling" {
  description = "AWS adds and removes readers by their CPU, off by default. max_readers counts all readers, also those in instances, which always stay. cpu_percent: the target for the average of all readers. scale_in = false only adds readers and never removes one by CPU. Needs two instances. Not with global.id. New readers are not in Terraform: delete them before you delete the cluster, see the README. schedules: another min and max number of readers at the time in expression, such as cron(0 7 ? * MON-FRI *), in timezone, by a label of yours."
  type = object({
    max_readers = number
    cpu_percent = optional(number, 60)
    scale_in    = optional(bool, true)
    schedules = optional(map(object({
      expression = string
      timezone   = optional(string, "UTC")
      min        = number
      max        = number
    })), {})
  })
  default = null

  validation {
    condition     = var.reader_auto_scaling == null ? true : alltrue([for label, item in var.reader_auto_scaling.schedules : try(can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", item.expression)) && can(regex("^[A-Za-z0-9_+/-]{1,50}$", item.timezone)) && floor(item.min) == item.min && floor(item.max) == item.max && item.min <= item.max && item.min >= length(var.instances) - 1 && item.max <= 15, false)])
    error_message = "reader_auto_scaling.schedules need labels of lowercase letters, digits and single -, expression cron(...), rate(...) or at(...), a timezone such as Europe/Berlin, and whole numbers min and max: min not below the readers in instances, max not above 15. Got ${jsonencode(try(var.reader_auto_scaling.schedules, null))}."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : try(contains(range(1, 16), var.reader_auto_scaling.max_readers), false)
    error_message = "reader_auto_scaling.max_readers must be a whole number from 1 to 15. Got ${jsonencode(var.reader_auto_scaling)}."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : var.reader_auto_scaling.cpu_percent >= 10 && var.reader_auto_scaling.cpu_percent <= 90
    error_message = "reader_auto_scaling.cpu_percent must be 10 to 90. Got ${jsonencode(var.reader_auto_scaling)}."
  }

  validation {
    condition     = var.reader_auto_scaling == null ? true : length(var.instances) >= 2 && try(var.reader_auto_scaling.max_readers >= length(var.instances) - 1, true)
    error_message = "reader_auto_scaling needs at least two instances, and max_readers must not be below the readers in instances. Got ${length(var.instances)} instances and ${jsonencode(var.reader_auto_scaling)}."
  }

  validation {
    condition     = var.reader_auto_scaling == null || var.global.id == null
    error_message = "reader_auto_scaling does not work with global.id: AWS has no auto scaling for the joined Regions of a global database. Add entries to instances instead."
  }
}

variable "endpoints" {
  description = "More host names by your own label, at most 5, each for a part of the instances. type: reader (default) or any. instances: only these labels of instances. excluded_instances: all but these, also new ones and those of auto scaling. A change of the label or type makes a new one."
  type = map(object({
    type               = optional(string, "reader")
    instances          = optional(set(string), null)
    excluded_instances = optional(set(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.endpoints) <= 5 && alltrue([for label, endpoint in var.endpoints : endpoint != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label))])
    error_message = "endpoints allows 5 entries, not null, with labels of lowercase letters, digits and single -, not at the start or end. Got ${join(", ", keys(var.endpoints))}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(contains(["reader", "any"], endpoint.type), false)])
    error_message = "endpoints[*].type must be reader or any. Got ${jsonencode({ for label, endpoint in var.endpoints : label => try(endpoint.type, null) })}."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try((endpoint.instances == null) != (endpoint.excluded_instances == null), false)])
    error_message = "endpoints[*] needs either instances or excluded_instances. Without them it is the same as the output reader_endpoint."
  }

  validation {
    condition     = alltrue([for endpoint in values(var.endpoints) : try(length(setunion(coalesce(endpoint.instances, []), coalesce(endpoint.excluded_instances, []))) > 0 && length(setsubtract(setunion(coalesce(endpoint.instances, []), coalesce(endpoint.excluded_instances, [])), keys(var.instances))) == 0, true)])
    error_message = "endpoints[*].instances and excluded_instances need at least one label, and only labels of instances: ${join(", ", keys(var.instances))}. Got ${jsonencode({ for label, endpoint in var.endpoints : label => [try(endpoint.instances, null), try(endpoint.excluded_instances, null)] })}."
  }
}

variable "subnet_ids" {
  description = "Private subnets, all in one VPC and in at least two zones, better three. The instances spread over their zones in the order of the list. Subnets of another VPC need a new cluster."
  type        = list(string)
  nullable    = false

  validation {
    condition     = alltrue([for subnet in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))])
    error_message = "subnet_ids must be subnet IDs. Got ${jsonencode(var.subnet_ids)}."
  }

  validation {
    condition     = length(var.subnet_ids) >= 2 && length(var.subnet_ids) <= 20 && length(distinct(var.subnet_ids)) == length(var.subnet_ids)
    error_message = "subnet_ids needs 2 to 20 different subnets. Got ${length(var.subnet_ids)}: ${jsonencode(var.subnet_ids)}."
  }
}

variable "security_group_ids" {
  description = "Your security groups for the cluster. They must allow the port from the apps, TCP 8182 by default, and TCP 443 for the private endpoints of analytics_graphs. The module opens nothing itself."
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

variable "port" {
  description = "TCP port of the cluster, 1150 to 65535. Cannot change for a running cluster."
  type        = number
  default     = 8182
  nullable    = false

  validation {
    condition     = var.port >= 1150 && var.port <= 65535 && floor(var.port) == var.port
    error_message = "port must be a whole number from 1150 to 65535. Got ${var.port}."
  }
}

variable "public_access" {
  description = "Gives every instance a public address, off by default. Needs iam_login and subnets with a route to an internet gateway. Your security group still decides who can connect: never open it to 0.0.0.0/0. A change makes all instances new, with an outage."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.public_access || var.iam_login
    error_message = "public_access needs iam_login = true: AWS requires it, and without it everybody who reaches the port could read and delete the graph."
  }
}

variable "encryption" {
  description = "Encryption at rest of the cluster, its backups and its log groups: customer_key uses kms_key_arn, aws_key uses the AWS key aws/rds. Cannot be off, and cannot change for a running cluster."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your symmetric KMS key, in the same account and Region. Needed with customer_key, not allowed with aws_key. Create it with security/kms. Cannot change for a running cluster."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null || can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN. Key IDs and aliases are not accepted. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "kms_key_arn is needed exactly when encryption is customer_key. Got encryption \"${var.encryption}\" and kms_key_arn \"${coalesce(var.kms_key_arn, "null")}\"."
  }
}

variable "iam_login" {
  description = "Every query needs an IAM identity with a right on this cluster, on by default. Neptune has no users and passwords: with false, everybody who reaches the port can do everything. A change restarts the cluster."
  type        = bool
  default     = true
  nullable    = false
}

variable "associated_roles" {
  description = "Your IAM roles that the cluster may take on, by your own label, at most 5: for loads from S3, exports and Neptune ML. They must trust rds.amazonaws.com."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.associated_roles) <= 5 && alltrue([for arn in values(var.associated_roles) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))])
    error_message = "associated_roles allows 5 ARNs of IAM roles. Got ${jsonencode(var.associated_roles)}."
  }

  validation {
    condition     = length(distinct(values(var.associated_roles))) == length(var.associated_roles)
    error_message = "associated_roles must not name a role twice. Got ${jsonencode(var.associated_roles)}."
  }
}

variable "io_optimized" {
  description = "I/O-Optimized storage: no charge for reads and writes, but a higher price for instances and storage. Off by default. AWS allows one change in 30 days."
  type        = bool
  default     = false
  nullable    = false
}

variable "parameters" {
  description = "Parameters of Neptune by name, such as { neptune_query_timeout = \"60000\", neptune_streams = \"1\" }. The module puts each one into the right group. All but neptune_slow_query_log_threshold need a restart of every instance, by hand. Not those for logs: use logs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(setsubtract(keys(var.parameters), local.parameter_names)) == 0
    error_message = "parameters takes ${join(", ", sort(local.parameter_names))}. The module sets the ones for logs itself, see logs. Got ${join(", ", keys(var.parameters))}."
  }

  validation {
    condition     = alltrue([for name, value in var.parameters : try(length(value) > 0, false)])
    error_message = "parameters must have a value each. To go back to the default of AWS, leave the parameter out."
  }

  validation {
    condition     = alltrue([for name, range in local.parameter_ranges : try(tonumber(var.parameters[name]) >= range[0] && tonumber(var.parameters[name]) <= range[1] && floor(tonumber(var.parameters[name])) == tonumber(var.parameters[name]), !contains(keys(var.parameters), name))])
    error_message = "parameters are out of range. Allowed whole numbers: ${join(", ", [for name, range in local.parameter_ranges : "${name} ${range[0]} to ${range[1]}"])}. Got ${jsonencode(var.parameters)}."
  }

  validation {
    condition     = contains(["enabled", "viaQueryHint"], coalesce(lookup(var.parameters, "neptune_dfe_query_engine", null), "enabled"))
    error_message = "parameters.neptune_dfe_query_engine must be enabled or viaQueryHint. Got \"${coalesce(lookup(var.parameters, "neptune_dfe_query_engine", null), "null")}\"."
  }

  validation {
    condition     = !can(regex("(?i)streams *=", lookup(var.parameters, "neptune_lab_mode", "")))
    error_message = "parameters.neptune_lab_mode must not have Streams, which AWS has deprecated there. Use neptune_streams = \"1\"."
  }
}

variable "backup_retention_days" {
  description = "Days that AWS keeps the automatic backups, 1 to 35. They cannot be off. You can go back to any time in these days, into a new cluster."
  type        = number
  default     = 7
  nullable    = false

  validation {
    condition     = contains(range(1, 36), var.backup_retention_days)
    error_message = "backup_retention_days must be a whole number from 1 to 35. Got ${var.backup_retention_days}."
  }
}

variable "backup_window" {
  description = "Daily time for the backup in UTC, at least 30 minutes, such as 01:00-02:00. By default AWS picks it. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition = var.backup_window == null ? true : can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]-([01][0-9]|2[0-3]):[0-5][0-9]$", var.backup_window)) && try((
      tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
      -tonumber(substr(var.backup_window, 0, 2)) * 60 - tonumber(substr(var.backup_window, 3, 2))
      + 1440
    ) % 1440 >= 30, false)
    error_message = "backup_window must look like 01:00-02:00, in UTC, and be at least 30 minutes long. Got \"${coalesce(var.backup_window, "null")}\"."
  }

  validation {
    condition = var.backup_window == null || var.maintenance_window == null ? true : try(alltrue([
      for backup in [{
        start = tonumber(substr(var.backup_window, 0, 2)) * 60 + tonumber(substr(var.backup_window, 3, 2))
        end   = tonumber(substr(var.backup_window, 6, 2)) * 60 + tonumber(substr(var.backup_window, 9, 2))
      }] :
      (local.maintenance_start - backup.start + 10080) % 1440 >= (backup.end - backup.start + 1440) % 1440
      && (local.maintenance_start - backup.start + 10080) % 1440 + local.maintenance_minutes <= 1440
    ]), true)
    error_message = "backup_window and maintenance_window must not overlap. Got \"${coalesce(var.backup_window, "null")}\" and \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "maintenance_window" {
  description = "Weekly time for updates in UTC, 30 minutes to 24 hours, such as sun:03:00-sun:04:00. By default AWS picks it. Removing it later keeps the last window."
  type        = string
  default     = null

  validation {
    condition = var.maintenance_window == null ? true : can(regex("^(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]-(mon|tue|wed|thu|fri|sat|sun):([01][0-9]|2[0-3]):[0-5][0-9]$", var.maintenance_window)) && try(alltrue([
      for minutes in [(
        index(local.weekdays, substr(var.maintenance_window, 10, 3)) * 1440
        -index(local.weekdays, substr(var.maintenance_window, 0, 3)) * 1440
        + tonumber(substr(var.maintenance_window, 14, 2)) * 60 + tonumber(substr(var.maintenance_window, 17, 2))
        -tonumber(substr(var.maintenance_window, 4, 2)) * 60 - tonumber(substr(var.maintenance_window, 7, 2))
        + 10080
      ) % 10080] : minutes >= 30 && minutes <= 1440
    ]), false)
    error_message = "maintenance_window must look like sun:03:00-sun:04:00, in lowercase and in UTC, and be 30 minutes to 24 hours long. Got \"${coalesce(var.maintenance_window, "null")}\"."
  }
}

variable "deletion_protection" {
  description = "AWS refuses to delete the cluster and its data, on by default. It does not protect single instances. To delete the cluster, set it to false and apply first: a refused delete still removes the instances, and takes a cluster out of its global database for good."
  type        = bool
  default     = true
  nullable    = false
}

variable "final_snapshot" {
  description = "Makes the snapshot <cluster name>-final when the cluster is deleted, on by default. It stays and costs money. To change it, apply before the delete."
  type        = bool
  default     = true
  nullable    = false
}

variable "restore" {
  description = "Makes the new cluster from a snapshot: { snapshot_id }, its name or ARN. Only for a new cluster: later changes are ignored. Not with global.id."
  type        = object({ snapshot_id = string })
  default     = null

  validation {
    condition     = var.restore == null ? true : can(regex("^(arn:aws[a-z-]*:rds:[a-z0-9-]+:[0-9]{12}:cluster-snapshot:)?(rds:)?[A-Za-z][A-Za-z0-9-]{0,254}$", var.restore.snapshot_id))
    error_message = "restore.snapshot_id must be the name or ARN of a snapshot of a Neptune cluster. Got \"${try(coalesce(var.restore.snapshot_id, "null"), "null")}\"."
  }

  validation {
    condition     = var.restore == null || var.global.id == null
    error_message = "restore does not work with global.id: a joined cluster gets its data from the primary cluster."
  }
}

variable "global" {
  description = "Global database, off by default: the same graph in up to 6 Regions, one of them writes. create = true makes one from this cluster. id joins the one of another call in another Region, only for a new cluster. Not with db.t3 and db.t4g."
  type = object({
    create = optional(bool, false)
    id     = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.global.create && var.global.id != null)
    error_message = "global takes create = true for the first Region, or id for the others, not both."
  }

  validation {
    condition     = var.global.id == null || can(regex("^[A-Za-z][0-9A-Za-z-]{0,254}$", var.global.id))
    error_message = "global.id must be the ID of a global database, the output global_id of the first call. Got \"${coalesce(var.global.id, "null")}\"."
  }
}

variable "logs" {
  description = "Logs in CloudWatch, off by default. types: audit (every query and who sent it) and slowquery (queries over 5 seconds, see neptune_slow_query_log_threshold), default both. retention_days: 3 by default, 0 never ends. On a running cluster, audit starts after a restart of every instance."
  type = object({
    create         = optional(bool, false)
    types          = optional(set(string), ["audit", "slowquery"])
    retention_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["audit", "slowquery"])) == 0
    error_message = "logs.types takes audit and slowquery, at least one. Got ${join(", ", var.logs.types)}."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_days)
    error_message = "logs.retention_days must be 0 (never ends), 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288 or 3653. Got ${var.logs.retention_days}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. disabled skips single keys, thresholds changes them. cache_hit_ratio, client_errors, free_memory and global_lag exist only with an entry in thresholds, because only you know what is normal. A graph in analytics_graphs has the keys <label>_storage, <label>_queued_requests and so on. The README lists all keys."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), concat(["cache_hit_ratio", "capacity", "client_errors", "cpu", "free_memory", "global_lag", "queued_requests", "replica_lag", "server_errors", "storage_left", "surplus_credits"], flatten([for label in keys(var.analytics_graphs) : [for key in ["client_errors", "cpu", "queued_requests", "server_errors", "storage", "throttled_requests"] : "${label}_${key}"]])))) == 0
    error_message = "alarms.disabled and thresholds take cache_hit_ratio, capacity, client_errors, cpu, free_memory, global_lag, queued_requests, replica_lag, server_errors, storage_left and surplus_credits, and for each graph in analytics_graphs <label>_client_errors, <label>_cpu, <label>_queued_requests, <label>_server_errors, <label>_storage and <label>_throttled_requests. Got ${join(", ", setunion(var.alarms.disabled, keys(var.alarms.thresholds)))}."
  }

  validation {
    condition     = alltrue([for key, threshold in var.alarms.thresholds : try(threshold >= 0 && (threshold <= 100 || !(contains(["cache_hit_ratio", "capacity", "cpu"], key) || endswith(key, "_cpu") || endswith(key, "_storage"))), false)])
    error_message = "alarms.thresholds must be 0 or more, and at most 100 for cache_hit_ratio, capacity, cpu, <label>_cpu and <label>_storage, which are percent. Got ${jsonencode(var.alarms.thresholds)}."
  }

  validation {
    condition     = (!contains(keys(var.alarms.thresholds), "capacity") || local.uses_serverless) && (!contains(keys(var.alarms.thresholds), "surplus_credits") || local.uses_burstable)
    error_message = "alarms.thresholds.capacity works only with db.serverless, and surplus_credits only with db.t3 or db.t4g. Got ${jsonencode(local.instance_classes)}."
  }
}

variable "alerts" {
  description = "Messages about the cluster and its instances to an SNS topic, by your own label, off by default. events: categories of AWS, by default availability, failover, failure, maintenance and notification. The README lists all. enabled = false pauses it. The topic and its key must allow events.rds.amazonaws.com."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["availability", "failover", "failure", "maintenance", "notification"])
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, alert in var.alerts : alert != null && can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", label)) && length(label) <= 100])
    error_message = "alerts must not be null, and labels have at most 100 lowercase letters, digits and single -, not at the start or end. Got ${join(", ", keys(var.alerts))}."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn)), false)])
    error_message = "alerts[*].sns_topic_arn must be the ARN of a standard SNS topic. Neptune cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : try(length(alert.events) > 0 && length(setsubtract(alert.events, flatten(values(local.alert_events)))) == 0, false)])
    error_message = "alerts[*].events takes ${join(", ", sort(distinct(flatten(values(local.alert_events)))))}, at least one. Got ${jsonencode({ for label, alert in var.alerts : label => try(alert.events, null) })}."
  }
}

variable "analytics_graphs" {
  description = "Graphs of Neptune Analytics that you made with the AWS CLI, by your own label, none by default. The module adds the private endpoint, IAM policies and alarms; the README has the commands to make one. id: the ID of the graph, such as g-0123456789, in the same account and Region. type: provisioned (default) or session, which stops by itself: its policies may also start it. private_endpoint: access from the VPC, on by default; false for a public graph. It has the subnets and security groups of the cluster, or its own subnet_ids and security_group_ids."
  type = map(object({
    id                 = string
    type               = optional(string, "provisioned")
    private_endpoint   = optional(bool, true)
    subnet_ids         = optional(list(string), null)
    security_group_ids = optional(list(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, graph in var.analytics_graphs : graph != null && can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", label))])
    error_message = "analytics_graphs must not be null, and labels start with a lowercase letter and have only lowercase letters, digits and single -, not at the end. Got ${join(", ", keys(var.analytics_graphs))}."
  }

  validation {
    condition     = alltrue([for graph in values(var.analytics_graphs) : try(can(regex("^g-[a-z0-9]{10}$", graph.id)), false)])
    error_message = "analytics_graphs[*].id must be the ID of a graph, such as g-0123456789, not its name or ARN. Got ${jsonencode({ for label, graph in var.analytics_graphs : label => try(graph.id, null) })}."
  }

  validation {
    condition     = length(distinct([for graph in values(var.analytics_graphs) : try(graph.id, null)])) == length(var.analytics_graphs)
    error_message = "analytics_graphs must not name a graph twice. Got ${jsonencode({ for label, graph in var.analytics_graphs : label => try(graph.id, null) })}."
  }

  validation {
    condition     = alltrue([for graph in values(var.analytics_graphs) : try(contains(["provisioned", "session"], graph.type), false)])
    error_message = "analytics_graphs[*].type must be provisioned or session. Got ${jsonencode({ for label, graph in var.analytics_graphs : label => try(graph.type, null) })}."
  }

  validation {
    condition     = alltrue([for graph in values(var.analytics_graphs) : try(graph.private_endpoint || (graph.subnet_ids == null && graph.security_group_ids == null), true)])
    error_message = "analytics_graphs[*].subnet_ids and security_group_ids belong to the private endpoint. Leave them out with private_endpoint = false."
  }

  validation {
    condition = alltrue([
      for graph in values(var.analytics_graphs) : try(!graph.private_endpoint, true) ? true : alltrue([
        length(coalesce(graph.subnet_ids, var.subnet_ids)) >= 1, length(coalesce(graph.subnet_ids, var.subnet_ids)) <= 6,
        alltrue([for subnet in coalesce(graph.subnet_ids, []) : can(regex("^subnet-[0-9a-f]{8,17}$", subnet))]),
        length(distinct(coalesce(graph.subnet_ids, []))) == length(coalesce(graph.subnet_ids, [])),
      ])
    ])
    error_message = "The private endpoint of a graph takes 1 to 6 different subnet IDs. Got ${jsonencode({ for label, graph in var.analytics_graphs : label => try(graph.subnet_ids, null) })}, and null means subnet_ids of the cluster: ${jsonencode(var.subnet_ids)}. Set analytics_graphs[*].subnet_ids."
  }

  validation {
    condition = alltrue([
      for graph in values(var.analytics_graphs) : try(!graph.private_endpoint, true) ? true : alltrue([
        length(coalesce(graph.security_group_ids, var.security_group_ids)) >= 1, length(coalesce(graph.security_group_ids, var.security_group_ids)) <= 10,
        alltrue([for group in coalesce(graph.security_group_ids, []) : can(regex("^sg-[0-9a-f]{8,17}$", group))]),
        length(distinct(coalesce(graph.security_group_ids, []))) == length(coalesce(graph.security_group_ids, [])),
      ])
    ])
    error_message = "The private endpoint of a graph takes 1 to 10 different security group IDs. Got ${jsonencode({ for label, graph in var.analytics_graphs : label => try(graph.security_group_ids, null) })}, and null means security_group_ids of the cluster."
  }
}

variable "analytics_import" {
  description = "Role that lets Neptune Analytics read files for an import, off by default. bucket_arn: your existing bucket in this Region. kms_key_arn: its KMS key, if it has one. Not enough for an import straight from a Neptune cluster, see the README. Terraform starts no import."
  type = object({
    bucket_arn               = string
    kms_key_arn              = optional(string, null)
    managed_policy_arns      = optional(list(string), [])
    permissions_boundary_arn = optional(string, null)
  })
  default = null

  validation {
    condition     = var.analytics_import == null ? true : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.analytics_import.bucket_arn))
    error_message = "analytics_import.bucket_arn must be the ARN of a bucket, without a path. Got \"${try(coalesce(var.analytics_import.bucket_arn, "null"), "null")}\"."
  }

  validation {
    condition     = try(var.analytics_import.kms_key_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.analytics_import.kms_key_arn))
    error_message = "analytics_import.kms_key_arn must be a KMS key ARN. Got \"${try(coalesce(var.analytics_import.kms_key_arn, "null"), "null")}\"."
  }

  validation {
    condition     = var.analytics_import == null ? true : alltrue([for arn in var.analytics_import.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "analytics_import.managed_policy_arns must be ARNs of IAM policies. Got ${jsonencode(try(var.analytics_import.managed_policy_arns, []))}."
  }

  validation {
    condition     = try(var.analytics_import.permissions_boundary_arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.analytics_import.permissions_boundary_arn))
    error_message = "analytics_import.permissions_boundary_arn must be the ARN of an IAM policy. Got \"${try(coalesce(var.analytics_import.permissions_boundary_arn, "null"), "null")}\"."
  }
}
