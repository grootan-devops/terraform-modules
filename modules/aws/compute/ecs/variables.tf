variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change makes everything new."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter or digit and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change makes everything new."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>, which is also the name of the cluster. Services are called <application>-<environment>-<name>-<service>. A change makes everything new."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.name))
    error_message = "name must start with a letter or digit and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "<application>-<environment>-<name> must have at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags, also for servers, running copies and their disks. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws:, which AWS reserves."
  }
}

variable "network" {
  description = "Network of the services: subnet_ids (private, in two zones), security_group_ids (your own, the module opens no port), and one_zone = true allows a single zone. Each service can have its own. Null when every service brings its own, or without services."
  type = object({
    subnet_ids         = list(string)
    security_group_ids = list(string)
    one_zone           = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.network == null ? true : length(var.network.subnet_ids) >= 1 && length(var.network.subnet_ids) <= 16 && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids needs 1 to 16 subnet IDs, subnet-... Got ${jsonencode(try(var.network.subnet_ids, null))}."
  }

  validation {
    condition     = var.network == null ? true : length(var.network.security_group_ids) >= 1 && length(var.network.security_group_ids) <= 5 && alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "network.security_group_ids needs 1 to 5 security group IDs, sg-... Got ${jsonencode(try(var.network.security_group_ids, null))}."
  }
}

variable "encryption" {
  description = "Encryption of the logs, the temporary disk of Fargate and all EBS volumes: customer_key uses kms_key_arn, aws_key uses keys of AWS. There is no off. A change counts for new copies."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. Not a multi-Region key: Fargate does not take it. The key must allow CloudWatch Logs and Fargate, see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias and not a multi-Region key. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption customer_key, and leave it out with aws_key."
  }
}

variable "permissions_boundary_arn" {
  description = "Permissions boundary for the roles that the module makes."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be null or the ARN of an IAM policy. Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "existing_cluster" {
  description = "An ECS cluster of this account and Region in place of a new one, as { arn }: a second call can add its services to the cluster of the first. cluster, managed_servers, own_servers and daemons then belong to the call that made the cluster. A change makes the services new."
  type        = object({ arn = string })
  default     = null

  validation {
    condition     = var.existing_cluster == null ? true : can(regex("^arn:aws[a-z-]*:ecs:[a-z0-9-]+:[0-9]{12}:cluster/[A-Za-z0-9_-]{1,255}$", var.existing_cluster.arn))
    error_message = "existing_cluster.arn must be the ARN of an ECS cluster. Got \"${var.existing_cluster == null ? "null" : var.existing_cluster.arn}\"."
  }
}

variable "cluster_details" {
  description = "Only with existing_cluster: what the services need to know about that cluster. Pass the output cluster_details of the call that made it. capacity_providers: label to name and runs_on (fargate, managed_servers or own_servers), only needed for servers. shell_logs: log_group_arn and kms_key_arn, needed when the cluster writes shell sessions to a log group."
  type = object({
    capacity_providers = optional(map(object({ name = string, runs_on = string })), {})
    shell_logs         = optional(object({ log_group_arn = string, kms_key_arn = optional(string) }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.cluster_details.capacity_providers : label if !(contains(["fargate", "managed_servers", "own_servers"], item.runs_on) && can(regex("^[A-Za-z0-9_-]{1,255}$", item.name)) && (item.runs_on == "fargate" ? lookup({ fargate = "FARGATE", fargate_spot = "FARGATE_SPOT" }, label, "") == item.name : !contains(["fargate", "fargate_spot"], label)))]) == 0
    error_message = "cluster_details.capacity_providers needs the name of a capacity provider, and runs_on as fargate, managed_servers or own_servers. The labels fargate and fargate_spot always mean FARGATE and FARGATE_SPOT. Invalid: ${join(", ", [for label, item in var.cluster_details.capacity_providers : label if !(contains(["fargate", "managed_servers", "own_servers"], item.runs_on) && can(regex("^[A-Za-z0-9_-]{1,255}$", item.name)) && (item.runs_on == "fargate" ? lookup({ fargate = "FARGATE", fargate_spot = "FARGATE_SPOT" }, label, "") == item.name : !contains(["fargate", "fargate_spot"], label)))])}."
  }

  validation {
    condition     = var.cluster_details.shell_logs == null ? true : can(regex("^arn:aws[a-z-]*:logs:[a-z0-9-]+:[0-9]{12}:log-group:[^:*]+$", var.cluster_details.shell_logs.log_group_arn)) && (var.cluster_details.shell_logs.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", var.cluster_details.shell_logs.kms_key_arn)))
    error_message = "cluster_details.shell_logs needs log_group_arn, the ARN of a log group without :* at the end, and kms_key_arn must be the ARN of a KMS key."
  }

  validation {
    condition     = var.existing_cluster != null || (length(var.cluster_details.capacity_providers) == 0 && var.cluster_details.shell_logs == null)
    error_message = "cluster_details is only used with existing_cluster."
  }
}

variable "cluster" {
  description = "Settings of the new cluster. default_capacity: where a service or job runs when it does not say it: fargate, fargate_spot (cheaper, AWS can stop it at any time), or labels of managed_servers or of own_servers, never mixed. base: so many tasks go there first, only one may have it; weight: share of the rest; {} sets none. container_insights: more metrics, paid: off, basic or enhanced. shell_logs = true writes what people do in a shell in a container (ECS Exec) to an own log group. log_retention_in_days counts for these two, 0 keeps them forever. namespace: arn of the default Service Connect namespace; it can change, but only the AWS CLI can remove it."
  type = object({
    default_capacity      = optional(map(object({ weight = optional(number, 1), base = optional(number, 0) })), { fargate = {} })
    container_insights    = optional(string, "off")
    shell_logs            = optional(bool, false)
    log_retention_in_days = optional(number, 3)
    namespace             = optional(object({ arn = string }))
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.existing_cluster == null || jsonencode(var.cluster) == jsonencode({ container_insights = "off", default_capacity = { fargate = { base = 0, weight = 1 } }, log_retention_in_days = 3, namespace = null, shell_logs = false })
    error_message = "With existing_cluster, leave out cluster: its settings belong to the call that makes the cluster."
  }

  validation {
    condition     = length(var.cluster.default_capacity) == 0 || anytrue([for item in values(var.cluster.default_capacity) : item.weight > 0])
    error_message = "cluster.default_capacity needs at least one entry with a weight above 0."
  }

  validation {
    condition     = length([for item in values(var.cluster.default_capacity) : item if item.base > 0]) <= 1
    error_message = "cluster.default_capacity allows a base above 0 in one entry only."
  }

  validation {
    condition     = length([for label, item in var.cluster.default_capacity : label if !(item.weight >= 0 && item.weight <= 1000 && floor(item.weight) == item.weight && item.base >= 0 && item.base <= 100000 && floor(item.base) == item.base)]) == 0
    error_message = "cluster.default_capacity weight must be a whole number from 0 to 1000, and base from 0 to 100000. Invalid: ${join(", ", [for label, item in var.cluster.default_capacity : label if !(item.weight >= 0 && item.weight <= 1000 && floor(item.weight) == item.weight && item.base >= 0 && item.base <= 100000 && floor(item.base) == item.base)])}."
  }

  validation {
    condition     = contains(["off", "basic", "enhanced"], var.cluster.container_insights)
    error_message = "cluster.container_insights must be off, basic or enhanced. Got \"${var.cluster.container_insights}\"."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.cluster.log_retention_in_days)
    error_message = "cluster.log_retention_in_days must be a value that CloudWatch Logs offers, such as 3, 7, 14, 30, 90 or 365. Got ${var.cluster.log_retention_in_days}."
  }

  validation {
    condition     = var.cluster.namespace == null ? true : can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:namespace/.+$", var.cluster.namespace.arn))
    error_message = "cluster.namespace.arn must be the ARN of a Cloud Map namespace."
  }
}

variable "managed_servers" {
  description = "Servers that AWS starts, updates and removes for you (ECS Managed Instances), by your own label. subnet_ids: in two zones, or one_zone = true. AWS picks the cheapest fitting type for each task; vcpus, memory_gib, gpus (min and max) and instance_types (types or patterns such as m7g.*) limit the choice. spot = true is cheaper, but AWS can take a server back at any time; it cannot change later. disk_size_gib: disk for images and data of all tasks on a server, 30 GiB, the least that the guide of AWS allows; raise it for large or many images. idle_seconds: how long an empty server stays, -1 for ever, null leaves it to AWS. detailed_monitoring costs extra. public_ips allows subnets that give public addresses."
  type = map(object({
    subnet_ids          = list(string)
    security_group_ids  = list(string)
    spot                = optional(bool, false)
    vcpus               = optional(object({ min = optional(number, 1), max = optional(number) }))
    memory_gib          = optional(object({ min = optional(number, 1), max = optional(number) }))
    gpus                = optional(object({ min = optional(number, 1), max = optional(number) }))
    instance_types      = optional(set(string), [])
    disk_size_gib       = optional(number, 30)
    idle_seconds        = optional(number)
    detailed_monitoring = optional(bool, false)
    one_zone            = optional(bool, false)
    public_ips          = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)) && !contains(keys(var.own_servers), label))]) == 0
    error_message = "managed_servers labels start with a lowercase letter, have at most 18 lowercase letters, digits and -, and are not in own_servers too. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)) && !contains(keys(var.own_servers), label))])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(length(item.subnet_ids) > 0 && length(distinct(item.subnet_ids)) == length(item.subnet_ids) && (length(item.subnet_ids) > 1 || item.one_zone) && alltrue([for id in item.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]))]) == 0
    error_message = "managed_servers subnet_ids must be different subnet IDs, at least two, or one with one_zone = true. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(length(item.subnet_ids) > 0 && length(distinct(item.subnet_ids)) == length(item.subnet_ids) && (length(item.subnet_ids) > 1 || item.one_zone) && alltrue([for id in item.subnet_ids : can(regex("^subnet-[0-9a-f]+$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(length(item.security_group_ids) > 0 && alltrue([for id in item.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]))]) == 0
    error_message = "managed_servers security_group_ids must have at least one security group ID. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(length(item.security_group_ids) > 0 && alltrue([for id in item.security_group_ids : can(regex("^sg-[0-9a-f]+$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(alltrue([for limit in [item.vcpus, item.memory_gib, item.gpus] : limit == null ? true : limit.min >= 1 && floor(limit.min) == limit.min && (limit.max == null ? true : limit.max >= limit.min && floor(limit.max) == limit.max)]))]) == 0
    error_message = "managed_servers vcpus, memory_gib and gpus take min and max as whole numbers from 1, and max must not be below min. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(alltrue([for limit in [item.vcpus, item.memory_gib, item.gpus] : limit == null ? true : limit.min >= 1 && floor(limit.min) == limit.min && (limit.max == null ? true : limit.max >= limit.min && floor(limit.max) == limit.max)]))])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(length(item.instance_types) <= 400 && alltrue([for type in item.instance_types : can(regex("^[a-z0-9*-]+[.][a-z0-9*-]+$", type)) && length(type) <= 30]))]) == 0
    error_message = "managed_servers instance_types must be types or patterns such as m7g.large or m7g.*, at most 400. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(length(item.instance_types) <= 400 && alltrue([for type in item.instance_types : can(regex("^[a-z0-9*-]+[.][a-z0-9*-]+$", type)) && length(type) <= 30]))])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(item.disk_size_gib >= 10 && item.disk_size_gib <= 65536 && floor(item.disk_size_gib) == item.disk_size_gib)]) == 0
    error_message = "managed_servers disk_size_gib must be a whole number from 10 to 65536. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(item.disk_size_gib >= 10 && item.disk_size_gib <= 65536 && floor(item.disk_size_gib) == item.disk_size_gib)])}."
  }

  validation {
    condition     = length([for label, item in var.managed_servers : label if !(item.idle_seconds == null ? true : item.idle_seconds >= -1 && item.idle_seconds <= 3600 && floor(item.idle_seconds) == item.idle_seconds)]) == 0
    error_message = "managed_servers idle_seconds must be a whole number from 0 to 3600, or -1. Invalid: ${join(", ", [for label, item in var.managed_servers : label if !(item.idle_seconds == null ? true : item.idle_seconds >= -1 && item.idle_seconds <= 3600 && floor(item.idle_seconds) == item.idle_seconds)])}."
  }

  validation {
    condition     = length(var.managed_servers) + length(var.own_servers) <= 18
    error_message = "managed_servers and own_servers allow 18 entries together: AWS takes 20 for a cluster, with the two of Fargate. Got ${length(var.managed_servers) + length(var.own_servers)}."
  }

  validation {
    condition     = length(var.managed_servers) + length(var.own_servers) == 0 || !can(regex("^(aws|ecs|fargate)", lower(var.application)))
    error_message = "With managed_servers or own_servers, application must not start with aws, ecs or fargate: AWS keeps these names for itself. Got \"${var.application}\"."
  }

  validation {
    condition     = length(var.managed_servers) == 0 || length([for key in keys(var.tags) : key if !can(regex("^[0-9A-Za-z_+=,.@:-]+$", key))]) == 0
    error_message = "With managed_servers, the keys of tags may have only letters, digits and - _ + = , . @ :, because servers show them in their metadata. Invalid keys: ${join(", ", [for key in keys(var.tags) : key if !can(regex("^[0-9A-Za-z_+=,.@:-]+$", key))])}."
  }

  validation {
    condition     = var.existing_cluster == null || length(var.managed_servers) == 0
    error_message = "With existing_cluster, leave out managed_servers: they belong to the call that makes the cluster."
  }
}

variable "managed_server_roles" {
  description = "Roles for managed_servers. By default the module makes both. infrastructure_role: own role that ECS uses to start and end the servers: arn. server_role: own role of the servers, which lets them join the cluster: arn. It is not the role of your apps. infrastructure_policy_arns and server_policy_arns: more policies for the roles that the module makes."
  type = object({
    infrastructure_role        = optional(object({ arn = string }))
    infrastructure_policy_arns = optional(list(string), [])
    server_role                = optional(object({ arn = string }))
    server_policy_arns         = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for role in [var.managed_server_roles.infrastructure_role, var.managed_server_roles.server_role] : role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))])
    error_message = "managed_server_roles infrastructure_role.arn and server_role.arn must be ARNs of IAM roles."
  }

  validation {
    condition     = alltrue([for arn in concat(var.managed_server_roles.infrastructure_policy_arns, var.managed_server_roles.server_policy_arns) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_server_roles infrastructure_policy_arns and server_policy_arns must be ARNs of IAM policies."
  }

  validation {
    condition     = (var.managed_server_roles.infrastructure_role == null || length(var.managed_server_roles.infrastructure_policy_arns) == 0) && (var.managed_server_roles.server_role == null || length(var.managed_server_roles.server_policy_arns) == 0)
    error_message = "managed_server_roles policies are for roles that the module makes, not for an own role."
  }

  validation {
    condition     = length(var.managed_servers) > 0 || (var.managed_server_roles.infrastructure_role == null && var.managed_server_roles.server_role == null && length(var.managed_server_roles.infrastructure_policy_arns) + length(var.managed_server_roles.server_policy_arns) == 0)
    error_message = "managed_server_roles is only used with managed_servers."
  }
}

variable "own_servers" {
  description = "Your own EC2 servers, by your own label: auto_scaling_group_arn of an existing Auto Scaling group whose servers join this cluster, see the README. It cannot change later. ECS sets how many servers run: target_percent is how full they may be, 100 without spare room. warmup_seconds: how long a new server needs. protect = true never removes a server with running tasks, and needs protection from scale in on the group."
  type = map(object({
    auto_scaling_group_arn = string
    target_percent         = optional(number, 100)
    warmup_seconds         = optional(number, 300)
    protect                = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.own_servers : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))]) == 0
    error_message = "own_servers labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.own_servers : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.own_servers : label if !(can(regex("^arn:aws[a-z-]*:autoscaling:[a-z0-9-]+:[0-9]{12}:autoScalingGroup:.+:autoScalingGroupName/.+$", item.auto_scaling_group_arn)))]) == 0
    error_message = "own_servers auto_scaling_group_arn must be the ARN of an Auto Scaling group. Invalid: ${join(", ", [for label, item in var.own_servers : label if !(can(regex("^arn:aws[a-z-]*:autoscaling:[a-z0-9-]+:[0-9]{12}:autoScalingGroup:.+:autoScalingGroupName/.+$", item.auto_scaling_group_arn)))])}."
  }

  validation {
    condition     = length([for label, item in var.own_servers : label if !(item.target_percent >= 1 && item.target_percent <= 100 && floor(item.target_percent) == item.target_percent && item.warmup_seconds >= 0 && item.warmup_seconds <= 10000 && floor(item.warmup_seconds) == item.warmup_seconds)]) == 0
    error_message = "own_servers target_percent must be a whole number from 1 to 100, and warmup_seconds from 0 to 10000. Invalid: ${join(", ", [for label, item in var.own_servers : label if !(item.target_percent >= 1 && item.target_percent <= 100 && floor(item.target_percent) == item.target_percent && item.warmup_seconds >= 0 && item.warmup_seconds <= 10000 && floor(item.warmup_seconds) == item.warmup_seconds)])}."
  }

  validation {
    condition     = var.existing_cluster == null || length(var.own_servers) == 0
    error_message = "With existing_cluster, leave out own_servers: they belong to the call that makes the cluster."
  }
}

variable "daemons" {
  description = "Agents that run once on every managed server, by your own label, such as a security or metrics agent. When a daemon stops, AWS replaces the server. servers: labels of managed_servers, all when null. vcpus and memory_mib: size of one agent. read_only = true: it cannot change its own disk. secrets: name to the ARN of a secret or parameter, secrets_kms_key_arns: keys of these secrets other than kms_key_arn. host_folders: folders of the server that the agent sees. temp_folders: path to MiB, folders in memory that the agent may write, such as { \"/tmp\" = 64 }. limits: such as nofile = { soft, hard }. stop_timeout_seconds: time to finish work after the stop signal. restart = {}: AWS starts an agent again that stopped after running at least after_seconds (300), and does not replace the server; not after ignored_exit_codes. drop_capabilities takes rights of Linux away, ALL takes all. privileged and capabilities give it power over the server. drain_percent: share of the servers replaced at the same time in an update. wait_minutes and alarm_names: after an update AWS waits so long and goes back when an alarm fires. managed_policy_arns and inline_policies (name to JSON): rights of the agent, or an own role: arn. execution_role: own role that starts the agent, execution_policy_arns: more policies for the one of the module. logs: own log group, 3 days."
  type = map(object({
    image                 = string
    servers               = optional(set(string))
    vcpus                 = optional(number, 0.25)
    memory_mib            = optional(number, 512)
    command               = optional(list(string), [])
    environment_variables = optional(map(string), {})
    secrets               = optional(map(string), {})
    secrets_kms_key_arns  = optional(list(string), [])
    health_check          = optional(object({ command = list(string), interval_seconds = optional(number, 30), timeout_seconds = optional(number, 5), retries = optional(number, 3), start_period_seconds = optional(number, 30) }))
    user                  = optional(string)
    read_only             = optional(bool, true)
    privileged            = optional(bool, false)
    capabilities          = optional(set(string), [])
    drop_capabilities     = optional(set(string), [])
    temp_folders          = optional(map(number), {})
    limits                = optional(map(object({ soft = number, hard = number })), {})
    stop_timeout_seconds  = optional(number)
    restart               = optional(object({ after_seconds = optional(number, 300), ignored_exit_codes = optional(list(number), []) }))
    host_folders          = optional(map(object({ host_path = string, path = string, read_only = optional(bool, true) })), {})
    drain_percent         = optional(number, 25)
    wait_minutes          = optional(number, 0)
    alarm_names           = optional(list(string), [])
    managed_policy_arns   = optional(list(string), [])
    inline_policies       = optional(map(string), {})
    role                  = optional(object({ arn = string }))
    execution_role        = optional(object({ arn = string }))
    execution_policy_arns = optional(list(string), [])
    logs                  = optional(object({ create = optional(bool, true), retention_in_days = optional(number, 3) }), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.daemons : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))]) == 0
    error_message = "daemons labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.daemons : label if !(can(regex("^[a-z][a-z0-9-]{0,17}$", label)))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(length(item.servers == null ? keys(var.managed_servers) : item.servers) > 0 && length(setsubtract(item.servers == null ? [] : item.servers, keys(var.managed_servers))) == 0)]) == 0
    error_message = "daemons run only on managed_servers: add one, and use its labels in servers. Invalid: ${join(", ", [for label, item in var.daemons : label if !(length(item.servers == null ? keys(var.managed_servers) : item.servers) > 0 && length(setsubtract(item.servers == null ? [] : item.servers, keys(var.managed_servers))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(can(regex("^[^[:space:]]{1,255}$", item.image)))]) == 0
    error_message = "daemons image must be the address of an image, without spaces. Invalid: ${join(", ", [for label, item in var.daemons : label if !(can(regex("^[^[:space:]]{1,255}$", item.image)))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(item.vcpus >= 0.125 && item.vcpus <= 192 && floor(item.vcpus * 1024) == item.vcpus * 1024 && item.memory_mib >= 64 && item.memory_mib <= 6291456 && floor(item.memory_mib) == item.memory_mib)]) == 0
    error_message = "daemons vcpus must be 0.125 to 192, and memory_mib a whole number from 64. Invalid: ${join(", ", [for label, item in var.daemons : label if !(item.vcpus >= 0.125 && item.vcpus <= 192 && floor(item.vcpus * 1024) == item.vcpus * 1024 && item.memory_mib >= 64 && item.memory_mib <= 6291456 && floor(item.memory_mib) == item.memory_mib)])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for name in concat(keys(item.environment_variables), keys(item.secrets)) : can(regex("^[^=[:space:]]+$", name))]) && length(setintersection(keys(item.environment_variables), keys(item.secrets))) == 0)]) == 0
    error_message = "daemons environment_variables and secrets need names without = and spaces, and no name in both. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for name in concat(keys(item.environment_variables), keys(item.secrets)) : can(regex("^[^=[:space:]]+$", name))]) && length(setintersection(keys(item.environment_variables), keys(item.secrets))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for arn in values(item.secrets) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+|ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+)$", arn))]))]) == 0
    error_message = "daemons secrets must be ARNs of secrets in Secrets Manager or parameters in SSM, never the value. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for arn in values(item.secrets) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+|ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+)$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(length(item.secrets_kms_key_arns) == 0 || length(item.secrets) > 0 && alltrue([for arn in item.secrets_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]))]) == 0
    error_message = "daemons secrets_kms_key_arns must be ARNs of KMS keys, and need secrets. Invalid: ${join(", ", [for label, item in var.daemons : label if !(length(item.secrets_kms_key_arns) == 0 || length(item.secrets) > 0 && alltrue([for arn in item.secrets_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(item.health_check == null ? true : length(item.health_check.command) > 0 && item.health_check.interval_seconds >= 5 && item.health_check.interval_seconds <= 300 && item.health_check.timeout_seconds >= 2 && item.health_check.timeout_seconds <= 60 && item.health_check.retries >= 1 && item.health_check.retries <= 10 && item.health_check.start_period_seconds >= 0 && item.health_check.start_period_seconds <= 300)]) == 0
    error_message = "daemons health_check needs a command, interval_seconds 5 to 300, timeout_seconds 2 to 60, retries 1 to 10 and start_period_seconds 0 to 300. Invalid: ${join(", ", [for label, item in var.daemons : label if !(item.health_check == null ? true : length(item.health_check.command) > 0 && item.health_check.interval_seconds >= 5 && item.health_check.interval_seconds <= 300 && item.health_check.timeout_seconds >= 2 && item.health_check.timeout_seconds <= 60 && item.health_check.retries >= 1 && item.health_check.retries <= 10 && item.health_check.start_period_seconds >= 0 && item.health_check.start_period_seconds <= 300)])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for capability in item.capabilities : can(regex("^[A-Z][A-Z_]+$", capability)) && !startswith(capability, "CAP_")]) && (length(item.capabilities) == 0 || !item.privileged))]) == 0
    error_message = "daemons capabilities must be names such as NET_ADMIN or SYS_PTRACE, without CAP_, and are not needed with privileged = true. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for capability in item.capabilities : can(regex("^[A-Z][A-Z_]+$", capability)) && !startswith(capability, "CAP_")]) && (length(item.capabilities) == 0 || !item.privileged))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for name, folder in item.host_folders : can(regex("^[A-Za-z0-9_-]{1,255}$", name)) && startswith(folder.host_path, "/") && startswith(folder.path, "/")]))]) == 0
    error_message = "daemons host_folders need a name with letters, digits, _ and -, and host_path and path that start with /. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for name, folder in item.host_folders : can(regex("^[A-Za-z0-9_-]{1,255}$", name)) && startswith(folder.host_path, "/") && startswith(folder.path, "/")]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(item.drain_percent >= 1 && item.drain_percent <= 100 && item.wait_minutes >= 0 && item.wait_minutes <= 1440 && floor(item.wait_minutes) == item.wait_minutes)]) == 0
    error_message = "daemons drain_percent must be 1 to 100, and wait_minutes a whole number from 0 to 1440. Invalid: ${join(", ", [for label, item in var.daemons : label if !(item.drain_percent >= 1 && item.drain_percent <= 100 && item.wait_minutes >= 0 && item.wait_minutes <= 1440 && floor(item.wait_minutes) == item.wait_minutes)])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for policy in values(item.inline_policies) : can(keys(jsondecode(policy)))]))]) == 0
    error_message = "daemons managed_policy_arns must be ARNs of IAM policies, and inline_policies JSON documents. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for arn in item.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for policy in values(item.inline_policies) : can(keys(jsondecode(policy)))]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for role in [item.role, item.execution_role] : role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))]) && (item.role == null || length(item.managed_policy_arns) + length(item.inline_policies) == 0) && (item.execution_role == null || length(item.execution_policy_arns) == 0) && alltrue([for arn in item.execution_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]))]) == 0
    error_message = "daemons role.arn and execution_role.arn must be ARNs of IAM roles, and execution_policy_arns of IAM policies. An own role takes no policies here. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for role in [item.role, item.execution_role] : role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))]) && (item.role == null || length(item.managed_policy_arns) + length(item.inline_policies) == 0) && (item.execution_role == null || length(item.execution_policy_arns) == 0) && alltrue([for arn in item.execution_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], item.logs.retention_in_days))]) == 0
    error_message = "daemons logs.retention_in_days must be a value that CloudWatch Logs offers, such as 3, 7, 14, 30, 90 or 365. Invalid: ${join(", ", [for label, item in var.daemons : label if !(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], item.logs.retention_in_days))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for capability in item.drop_capabilities : can(regex("^[A-Z][A-Z_]+$", capability)) && !startswith(capability, "CAP_")]) && length(setintersection(item.capabilities, item.drop_capabilities)) == 0 && (length(item.drop_capabilities) == 0 || !item.privileged))]) == 0
    error_message = "daemons drop_capabilities must be names such as NET_RAW or ALL, without CAP_, not in capabilities too, and do nothing with privileged = true. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for capability in item.drop_capabilities : can(regex("^[A-Z][A-Z_]+$", capability)) && !startswith(capability, "CAP_")]) && length(setintersection(item.capabilities, item.drop_capabilities)) == 0 && (length(item.drop_capabilities) == 0 || !item.privileged))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for path, size in item.temp_folders : can(regex("^/[^:]+$", path)) && size >= 1 && floor(size) == size && !contains(values(item.host_folders)[*].path, path)]))]) == 0
    error_message = "daemons temp_folders need paths that start with /, not the path of a host folder, and a size in MiB as a whole number from 1. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for path, size in item.temp_folders : can(regex("^/[^:]+$", path)) && size >= 1 && floor(size) == size && !contains(values(item.host_folders)[*].path, path)]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !(alltrue([for name, limit in item.limits : contains(["core", "cpu", "data", "fsize", "locks", "memlock", "msgqueue", "nice", "nofile", "nproc", "rss", "rtprio", "rttime", "sigpending", "stack"], name) && limit.soft <= limit.hard]))]) == 0
    error_message = "daemons limits must be names such as nofile or nproc, and soft must not be above hard. Invalid: ${join(", ", [for label, item in var.daemons : label if !(alltrue([for name, limit in item.limits : contains(["core", "cpu", "data", "fsize", "locks", "memlock", "msgqueue", "nice", "nofile", "nproc", "rss", "rtprio", "rttime", "sigpending", "stack"], name) && limit.soft <= limit.hard]))])}."
  }

  validation {
    condition     = length([for label, item in var.daemons : label if !((item.stop_timeout_seconds == null ? true : floor(item.stop_timeout_seconds) == item.stop_timeout_seconds && item.stop_timeout_seconds >= 2 && item.stop_timeout_seconds <= 86400) && (item.restart == null ? true : floor(item.restart.after_seconds) == item.restart.after_seconds && item.restart.after_seconds >= 60 && item.restart.after_seconds <= 1800 && length(item.restart.ignored_exit_codes) <= 50))]) == 0
    error_message = "daemons stop_timeout_seconds must be a whole number from 2 to 86400, restart.after_seconds from 60 to 1800, and restart.ignored_exit_codes takes at most 50. Invalid: ${join(", ", [for label, item in var.daemons : label if !((item.stop_timeout_seconds == null ? true : floor(item.stop_timeout_seconds) == item.stop_timeout_seconds && item.stop_timeout_seconds >= 2 && item.stop_timeout_seconds <= 86400) && (item.restart == null ? true : floor(item.restart.after_seconds) == item.restart.after_seconds && item.restart.after_seconds >= 60 && item.restart.after_seconds <= 1800 && length(item.restart.ignored_exit_codes) <= 50))])}."
  }

  validation {
    condition     = var.existing_cluster == null || length(var.daemons) == 0
    error_message = "With existing_cluster, leave out daemons: they belong to the call that makes the cluster."
  }
}

variable "services" {
  description = "The apps of the cluster, by your own label. Only image is needed, and port when the app takes requests. The label is part of all names: a change makes a new service. See the README for each field."
  type = map(object({
    image                 = string
    port                  = optional(number)
    command               = optional(list(string), [])
    entry_point           = optional(list(string), [])
    working_directory     = optional(string)
    user                  = optional(string)
    environment_variables = optional(map(string), {})
    secrets               = optional(map(string), {})
    secrets_kms_key_arns  = optional(list(string), [])
    read_only             = optional(bool, true)
    gpus                  = optional(number, 0)
    stop_timeout_seconds  = optional(number)
    depends_on            = optional(map(string), {})
    ports = optional(map(object({
      protocol     = optional(string, "tcp")
      app_protocol = optional(string)
    })), {})
    health_check = optional(object({
      command              = list(string)
      interval_seconds     = optional(number, 30)
      timeout_seconds      = optional(number, 5)
      retries              = optional(number, 3)
      start_period_seconds = optional(number, 30)
    }))
    mounts = optional(map(object({
      path      = string
      read_only = optional(bool, false)
    })), {})
    limits = optional(map(object({ soft = number, hard = number })), {})

    sidecars = optional(map(object({
      image                 = string
      essential             = optional(bool, true)
      command               = optional(list(string), [])
      entry_point           = optional(list(string), [])
      working_directory     = optional(string)
      user                  = optional(string)
      environment_variables = optional(map(string), {})
      secrets               = optional(map(string), {})
      read_only             = optional(bool, true)
      vcpus                 = optional(number)
      memory_mib            = optional(number)
      gpus                  = optional(number, 0)
      stop_timeout_seconds  = optional(number)
      depends_on            = optional(map(string), {})
      ports = optional(map(object({
        protocol     = optional(string, "tcp")
        app_protocol = optional(string)
      })), {})
      health_check = optional(object({
        command              = list(string)
        interval_seconds     = optional(number, 30)
        timeout_seconds      = optional(number, 5)
        retries              = optional(number, 3)
        start_period_seconds = optional(number, 30)
      }))
      mounts = optional(map(object({
        path      = string
        read_only = optional(bool, false)
      })), {})
      limits = optional(map(object({ soft = number, hard = number })), {})
    })), {})

    vcpus                 = optional(number, 0.25)
    memory_mib            = optional(number, 512)
    architecture          = optional(string, "arm64")
    ephemeral_storage_gib = optional(number)
    volumes = optional(map(object({
      efs = optional(object({
        file_system_arn  = string
        access_point_arn = string
      }))
      s3_files = optional(object({
        file_system_arn  = string
        access_point_arn = string
      }))
      ebs = optional(object({
        size_gib    = optional(number)
        snapshot_id = optional(string)
        type        = optional(string, "gp3")
        iops        = optional(number)
        throughput  = optional(number)
        file_system = optional(string, "xfs")
      }))
    })), {})

    capacity = optional(map(object({
      weight = optional(number, 1)
      base   = optional(number, 0)
    })))
    run_on_every_server = optional(bool, false)
    placement = optional(object({
      pack_by = optional(string)
      only_on = optional(list(string), [])
    }), {})
    network = optional(object({
      subnet_ids         = optional(list(string))
      security_group_ids = optional(list(string))
      one_zone           = optional(bool)
      public_ip          = optional(bool, false)
    }), {})

    load_balancers = optional(map(object({
      target_group_arn = string
      port             = optional(number)
      release = optional(object({
        other_target_group_arn = string
        listener_rule_arn      = string
        test_listener_rule_arn = optional(string)
      }))
    })), {})
    service_connect = optional(object({
      namespace_arn = optional(string)
      access_logs   = optional(bool, false)
      endpoints = optional(map(object({
        port                    = optional(number)
        listen_port             = optional(number)
        idle_timeout_seconds    = optional(number)
        request_timeout_seconds = optional(number)
        test_header             = optional(object({ name = string, value = string }))
      })), {})
    }))
    vpc_lattice = optional(map(object({
      target_group_arn = string
      port             = optional(number)
    })), {})
    cloud_map = optional(object({
      registry_arn = string
      port         = optional(number)
    }))
    health_check_grace_seconds = optional(number, 60)

    release = optional(object({
      managed_by       = optional(string, "terraform")
      type             = optional(string, "rolling")
      canary_percent   = optional(number)
      step_percent     = optional(number)
      wait_minutes     = optional(number)
      keep_old_minutes = optional(number)
      min_healthy      = optional(number)
      max_healthy      = optional(number)
      auto_rollback    = optional(bool, true)
      alarm_names      = optional(set(string), [])
      wait_until_done  = optional(bool, false)
      hooks = optional(map(object({
        stages     = list(string)
        lambda_arn = optional(string)
        details    = optional(map(string), {})
        pause = optional(object({
          timeout_minutes = optional(number, 1440)
          on_timeout      = optional(string, "rollback")
        }))
      })), {})
    }), {})

    copies = optional(object({
      min = optional(number, 1)
      max = optional(number)
    }), {})
    scaling = optional(object({
      cpu    = optional(number)
      memory = optional(number, 0)
      requests = optional(object({
        per_copy          = number
        load_balancer_arn = string
        load_balancer     = optional(string)
      }))
      queue = optional(object({
        name              = string
        messages_per_copy = number
      }))
      forecast              = optional(string, "off")
      forecast_lead_seconds = optional(number, 300)
      only_add              = optional(bool, false)
      paused                = optional(bool, false)
      schedules = optional(map(object({
        start_time = optional(string)
        end_time   = optional(string)
        expression = string
        timezone   = optional(string, "UTC")
        min        = number
        max        = number
      })), {})
      wait_after_adding_seconds   = optional(number, 300)
      wait_after_removing_seconds = optional(number, 300)
    }), {})

    role                       = optional(object({ arn = string }))
    managed_policy_arns        = optional(list(string), [])
    inline_policies            = optional(map(string), {})
    execution_role             = optional(object({ arn = string }))
    execution_policy_arns      = optional(list(string), [])
    infrastructure_role        = optional(object({ arn = string }))
    infrastructure_policy_arns = optional(list(string), [])
    deployer = optional(object({
      principal_arns      = map(string)
      repository_arns     = optional(map(string), {})
      managed_policy_arns = optional(list(string), [])
    }))

    shell_access = optional(bool, false)
    logs = optional(object({
      create            = optional(bool, true)
      retention_in_days = optional(number, 3)
    }), {})
    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.services : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)) && !contains(["shell", "cluster"], label) && !startswith(label, "daemon-") && !contains(concat(keys(var.managed_servers), keys(var.own_servers), keys(var.daemons)), label))]) == 0
    error_message = "services labels start with a lowercase letter and have at most 31 lowercase letters, digits and -. cluster, shell, daemon-... and the labels of servers and daemons are taken. Invalid: ${join(", ", [for label, item in var.services : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)) && !contains(["shell", "cluster"], label) && !startswith(label, "daemon-") && !contains(concat(keys(var.managed_servers), keys(var.own_servers), keys(var.daemons)), label))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : can(regex("^[^ ]{1,512}$", container.image))]))]) == 0
    error_message = "services image must be the address of an image, without spaces. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : can(regex("^[^ ]{1,512}$", container.image))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length(item.sidecars) <= 9 && alltrue([for name in keys(item.sidecars) : can(regex("^[a-z][a-z0-9_-]{0,62}$", name)) && name != "app"]))]) == 0
    error_message = "services sidecars take at most 9 entries. Labels start with a lowercase letter and have at most 63 lowercase letters, digits, _ and -. app is the name of the main container. Invalid: ${join(", ", [for label, item in var.services : label if !(length(item.sidecars) <= 9 && alltrue([for name in keys(item.sidecars) : can(regex("^[a-z][a-z0-9_-]{0,62}$", name)) && name != "app"]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name in concat(keys(container.environment_variables), keys(container.secrets)) : can(regex("^[^=[:space:]]+$", name))]])) && alltrue([for container in concat([item], values(item.sidecars)) : length(setintersection(keys(container.environment_variables), keys(container.secrets))) == 0]))]) == 0
    error_message = "services names in environment_variables and secrets take any name without = and spaces, and a name must not be in both. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name in concat(keys(container.environment_variables), keys(container.secrets)) : can(regex("^[^=[:space:]]+$", name))]])) && alltrue([for container in concat([item], values(item.sidecars)) : length(setintersection(keys(container.environment_variables), keys(container.secrets))) == 0]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for arn in values(container.secrets) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[^:]+(:[^:]*:[^:]*:[^:]*)?|ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+)$", arn))]])) && alltrue([for arn in item.secrets_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]))]) == 0
    error_message = "services secrets must be ARNs of Secrets Manager secrets, also with :<json key>:<stage>:<version> at the end, or of SSM parameters, never the value. secrets_kms_key_arns must be ARNs of KMS keys. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for arn in values(container.secrets) : can(regex("^arn:aws[a-z-]*:(secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[^:]+(:[^:]*:[^:]*:[^:]*)?|ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+)$", arn))]])) && alltrue([for arn in item.secrets_kms_key_arns : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/.+$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate" || contains(lookup(local.fargate_sizes, tostring(item.vcpus), []), item.memory_mib))]) == 0
    error_message = "services vcpus and memory_mib must be a pair that Fargate offers, such as 0.25 with 512, 1024 or 2048. See the README. Invalid: ${join(", ", [for label, item in var.services : label if !((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate" || contains(lookup(local.fargate_sizes, tostring(item.vcpus), []), item.memory_mib))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.vcpus >= 0.125 && item.vcpus <= 192 && floor(item.vcpus * 1024) == item.vcpus * 1024 && item.memory_mib >= 128 && floor(item.memory_mib) == item.memory_mib)]) == 0
    error_message = "services vcpus must be 0.125 to 192, and memory_mib a whole number from 128. Invalid: ${join(", ", [for label, item in var.services : label if !(item.vcpus >= 0.125 && item.vcpus <= 192 && floor(item.vcpus * 1024) == item.vcpus * 1024 && item.memory_mib >= 128 && floor(item.memory_mib) == item.memory_mib)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for sidecar in values(item.sidecars) : (sidecar.vcpus == null ? true : sidecar.vcpus >= 0.002) && (sidecar.memory_mib == null ? true : sidecar.memory_mib >= 6 && floor(sidecar.memory_mib) == sidecar.memory_mib)]) && sum(concat([0], [for sidecar in values(item.sidecars) : coalesce(sidecar.vcpus, 0)])) < item.vcpus && sum(concat([0], [for sidecar in values(item.sidecars) : coalesce(sidecar.memory_mib, 0)])) < item.memory_mib)]) == 0
    error_message = "services vcpus and memory_mib of all sidecars together must be less than those of the service, and memory_mib at least 6. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for sidecar in values(item.sidecars) : (sidecar.vcpus == null ? true : sidecar.vcpus >= 0.002) && (sidecar.memory_mib == null ? true : sidecar.memory_mib >= 6 && floor(sidecar.memory_mib) == sidecar.memory_mib)]) && sum(concat([0], [for sidecar in values(item.sidecars) : coalesce(sidecar.vcpus, 0)])) < item.vcpus && sum(concat([0], [for sidecar in values(item.sidecars) : coalesce(sidecar.memory_mib, 0)])) < item.memory_mib)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(contains(["arm64", "x86_64"], item.architecture))]) == 0
    error_message = "services architecture must be arm64 or x86_64. Invalid: ${join(", ", [for label, item in var.services : label if !(contains(["arm64", "x86_64"], item.architecture))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.ephemeral_storage_gib == null ? true : (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "fargate" && floor(item.ephemeral_storage_gib) == item.ephemeral_storage_gib && item.ephemeral_storage_gib >= 21 && item.ephemeral_storage_gib <= 200)]) == 0
    error_message = "services ephemeral_storage_gib must be a whole number from 21 to 200, and only on Fargate. Invalid: ${join(", ", [for label, item in var.services : label if !(item.ephemeral_storage_gib == null ? true : (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "fargate" && floor(item.ephemeral_storage_gib) == item.ephemeral_storage_gib && item.ephemeral_storage_gib >= 21 && item.ephemeral_storage_gib <= 200)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.gpus >= 0 && floor(container.gpus) == container.gpus && (container.gpus == 0 || (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate")]))]) == 0
    error_message = "services gpus must be a whole number, and Fargate has no GPUs. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.gpus >= 0 && floor(container.gpus) == container.gpus && (container.gpus == 0 || (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate")]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.stop_timeout_seconds == null ? true : floor(container.stop_timeout_seconds) == container.stop_timeout_seconds && container.stop_timeout_seconds >= 2 && ((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate" || container.stop_timeout_seconds <= 120)]))]) == 0
    error_message = "services stop_timeout_seconds must be a whole number from 2, and at most 120 on Fargate. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.stop_timeout_seconds == null ? true : floor(container.stop_timeout_seconds) == container.stop_timeout_seconds && container.stop_timeout_seconds >= 2 && ((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) != "fargate" || container.stop_timeout_seconds <= 120)]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.port == null ? true : item.port >= 1 && item.port <= 65535 && floor(item.port) == item.port) && alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for number, port in container.ports : can(regex("^[1-9][0-9]{0,4}$", number)) && tonumber(number) <= 65535 && contains(["tcp", "udp"], port.protocol) && (port.app_protocol == null ? true : contains(["http", "http2", "grpc"], port.app_protocol) && port.protocol == "tcp")]])))]) == 0
    error_message = "services port and the names in ports must be numbers from 1 to 65535, protocol tcp or udp, and app_protocol http, http2 or grpc, only with tcp. Invalid: ${join(", ", [for label, item in var.services : label if !((item.port == null ? true : item.port >= 1 && item.port <= 65535 && floor(item.port) == item.port) && alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for number, port in container.ports : can(regex("^[1-9][0-9]{0,4}$", number)) && tonumber(number) <= 65535 && contains(["tcp", "udp"], port.protocol) && (port.app_protocol == null ? true : contains(["http", "http2", "grpc"], port.app_protocol) && port.protocol == "tcp")]])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length(distinct(concat(distinct(concat(compact([item.port]), keys(item.ports))), flatten([for sidecar in values(item.sidecars) : keys(sidecar.ports)])))) == length(concat(distinct(concat(compact([item.port]), keys(item.ports))), flatten([for sidecar in values(item.sidecars) : keys(sidecar.ports)]))))]) == 0
    error_message = "services a port can be used by only one container, because all containers of a copy share one address. Invalid: ${join(", ", [for label, item in var.services : label if !(length(distinct(concat(distinct(concat(compact([item.port]), keys(item.ports))), flatten([for sidecar in values(item.sidecars) : keys(sidecar.ports)])))) == length(concat(distinct(concat(compact([item.port]), keys(item.ports))), flatten([for sidecar in values(item.sidecars) : keys(sidecar.ports)]))))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.health_check == null ? true : length(container.health_check.command) >= 1 && container.health_check.interval_seconds >= 5 && container.health_check.interval_seconds <= 300 && container.health_check.timeout_seconds >= 2 && container.health_check.timeout_seconds <= 60 && container.health_check.retries >= 1 && container.health_check.retries <= 10 && container.health_check.start_period_seconds >= 0 && container.health_check.start_period_seconds <= 300]))]) == 0
    error_message = "services health_check needs a command, such as [\"CMD-SHELL\", \"curl -f http://localhost:8080/health || exit 1\"]. interval_seconds 5 to 300, timeout_seconds 2 to 60, retries 1 to 10, start_period_seconds 0 to 300. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for container in concat([item], values(item.sidecars)) : container.health_check == null ? true : length(container.health_check.command) >= 1 && container.health_check.interval_seconds >= 5 && container.health_check.interval_seconds <= 300 && container.health_check.timeout_seconds >= 2 && container.health_check.timeout_seconds <= 60 && container.health_check.retries >= 1 && container.health_check.retries <= 10 && container.health_check.start_period_seconds >= 0 && container.health_check.start_period_seconds <= 300]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue(flatten([for name, container in merge({ app = item }, item.sidecars) : [for other, state in container.depends_on : other != name && contains(keys(merge({ app = item }, item.sidecars)), other) && contains(keys(local.container_states), state) && (state != "healthy" || try(merge({ app = item }, item.sidecars)[other].health_check != null, false)) && (!contains(["completed", "succeeded"], state) || (other != "app" && try(!item.sidecars[other].essential, false)))]])))]) == 0
    error_message = "services depends_on takes the label of another container (app is the main one) with started, completed, succeeded or healthy. healthy needs a health_check there, completed and succeeded need essential = false there. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue(flatten([for name, container in merge({ app = item }, item.sidecars) : [for other, state in container.depends_on : other != name && contains(keys(merge({ app = item }, item.sidecars)), other) && contains(keys(local.container_states), state) && (state != "healthy" || try(merge({ app = item }, item.sidecars)[other].health_check != null, false)) && (!contains(["completed", "succeeded"], state) || (other != "app" && try(!item.sidecars[other].essential, false)))]])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name, mount in container.mounts : contains(keys(item.volumes), name) && can(regex("^/[^:]*$", mount.path))]])))]) == 0
    error_message = "services mounts must be names in volumes, with a path that starts with /. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name, mount in container.mounts : contains(keys(item.volumes), name) && can(regex("^/[^:]*$", mount.path))]])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name, limit in container.limits : contains(["core", "cpu", "data", "fsize", "locks", "memlock", "msgqueue", "nice", "nofile", "nproc", "rss", "rtprio", "rttime", "sigpending", "stack"], name) && limit.soft <= limit.hard]])))]) == 0
    error_message = "services limits must be ulimits such as nofile, with soft not above hard. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue(flatten([for container in concat([item], values(item.sidecars)) : [for name, limit in container.limits : contains(["core", "cpu", "data", "fsize", "locks", "memlock", "msgqueue", "nice", "nofile", "nproc", "rss", "rtprio", "rttime", "sigpending", "stack"], name) && limit.soft <= limit.hard]])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for name, volume in item.volumes : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$", name)) && length([for kind in [volume.efs, volume.s3_files, volume.ebs] : true if kind != null]) <= 1]) && length([for volume in values(item.volumes) : volume if volume.ebs != null]) <= 1)]) == 0
    error_message = "services volumes names take at most 63 letters, digits, _ and -. A volume is one of efs, s3_files and ebs, and AWS allows only one ebs for each copy. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for name, volume in item.volumes : can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,62}$", name)) && length([for kind in [volume.efs, volume.s3_files, volume.ebs] : true if kind != null]) <= 1]) && length([for volume in values(item.volumes) : volume if volume.ebs != null]) <= 1)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.efs == null ? true : can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]+$", volume.efs.file_system_arn)) && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]+$", volume.efs.access_point_arn))]))]) == 0
    error_message = "services volumes efs needs the ARNs of an EFS file system and of an access point, both from storage/efs. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.efs == null ? true : can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]+$", volume.efs.file_system_arn)) && can(regex("^arn:aws[a-z-]*:elasticfilesystem:[a-z0-9-]+:[0-9]{12}:access-point/fsap-[0-9a-f]+$", volume.efs.access_point_arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.s3_files == null ? true : can(regex("^arn:aws[a-z-]*:s3files:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]{17,40}$", volume.s3_files.file_system_arn)) && can(regex("^arn:aws[a-z-]*:s3files:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]{17,40}/access-point/fsap-[0-9a-f]{17,40}$", volume.s3_files.access_point_arn)) && startswith(volume.s3_files.access_point_arn, "${volume.s3_files.file_system_arn}/")]))]) == 0
    error_message = "services volumes s3_files needs the ARN of a file system and of one of its access points, both from storage/s3/files. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.s3_files == null ? true : can(regex("^arn:aws[a-z-]*:s3files:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]{17,40}$", volume.s3_files.file_system_arn)) && can(regex("^arn:aws[a-z-]*:s3files:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]{17,40}/access-point/fsap-[0-9a-f]{17,40}$", volume.s3_files.access_point_arn)) && startswith(volume.s3_files.access_point_arn, "${volume.s3_files.file_system_arn}/")]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.ebs == null ? true : contains(["gp3", "io2", "st1", "sc1"], volume.ebs.type) && contains(["xfs", "ext4", "ext3"], volume.ebs.file_system) && (volume.ebs.size_gib != null || volume.ebs.snapshot_id != null) && (volume.ebs.size_gib == null ? true : floor(volume.ebs.size_gib) == volume.ebs.size_gib && volume.ebs.size_gib >= lookup({ io2 = 4, st1 = 125, sc1 = 125 }, volume.ebs.type, 1) && volume.ebs.size_gib <= 16384) && (volume.ebs.snapshot_id == null ? true : can(regex("^snap-[0-9a-f]{8,17}$", volume.ebs.snapshot_id)))]))]) == 0
    error_message = "services volumes ebs needs size_gib or snapshot_id, type gp3, io2, st1 or sc1, and file_system xfs, ext4 or ext3. size_gib: 1 to 16384 for gp3, from 4 for io2, from 125 for st1 and sc1. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.ebs == null ? true : contains(["gp3", "io2", "st1", "sc1"], volume.ebs.type) && contains(["xfs", "ext4", "ext3"], volume.ebs.file_system) && (volume.ebs.size_gib != null || volume.ebs.snapshot_id != null) && (volume.ebs.size_gib == null ? true : floor(volume.ebs.size_gib) == volume.ebs.size_gib && volume.ebs.size_gib >= lookup({ io2 = 4, st1 = 125, sc1 = 125 }, volume.ebs.type, 1) && volume.ebs.size_gib <= 16384) && (volume.ebs.snapshot_id == null ? true : can(regex("^snap-[0-9a-f]{8,17}$", volume.ebs.snapshot_id)))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.ebs == null ? true : (volume.ebs.iops == null ? volume.ebs.type != "io2" : volume.ebs.type == "gp3" ? volume.ebs.iops >= 3000 && volume.ebs.iops <= 16000 : volume.ebs.type == "io2" && volume.ebs.iops >= 100 && volume.ebs.iops <= 256000) && (volume.ebs.throughput == null ? true : volume.ebs.type == "gp3" && volume.ebs.throughput >= 125 && volume.ebs.throughput <= 1000)]))]) == 0
    error_message = "services volumes ebs.iops: 3000 to 16000 for gp3, 100 to 256000 and needed for io2, none for st1 and sc1. ebs.throughput: 125 to 1000, only for gp3. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for volume in values(item.volumes) : volume.ebs == null ? true : (volume.ebs.iops == null ? volume.ebs.type != "io2" : volume.ebs.type == "gp3" ? volume.ebs.iops >= 3000 && volume.ebs.iops <= 16000 : volume.ebs.type == "io2" && volume.ebs.iops >= 100 && volume.ebs.iops <= 256000) && (volume.ebs.throughput == null ? true : volume.ebs.type == "gp3" && volume.ebs.throughput >= 125 && volume.ebs.throughput <= 1000)]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.run_on_every_server || (length((item.capacity == null ? local.default_capacity : item.capacity)) >= 1 && length((item.capacity == null ? local.default_capacity : item.capacity)) <= 20 && alltrue([for name in keys((item.capacity == null ? local.default_capacity : item.capacity)) : contains(keys(local.capacity_providers), name)]) && length(distinct([for name in keys((item.capacity == null ? local.default_capacity : item.capacity)) : lookup(local.capacity_kinds, name, "unknown")])) == 1))]) == 0
    error_message = "services capacity needs fargate and fargate_spot, or labels of managed_servers, or labels of own_servers, never mixed. With existing_cluster the labels come from cluster_details. It is needed when cluster.default_capacity is {}. Invalid: ${join(", ", [for label, item in var.services : label if !(item.run_on_every_server || (length((item.capacity == null ? local.default_capacity : item.capacity)) >= 1 && length((item.capacity == null ? local.default_capacity : item.capacity)) <= 20 && alltrue([for name in keys((item.capacity == null ? local.default_capacity : item.capacity)) : contains(keys(local.capacity_providers), name)]) && length(distinct([for name in keys((item.capacity == null ? local.default_capacity : item.capacity)) : lookup(local.capacity_kinds, name, "unknown")])) == 1))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : floor(share.weight) == share.weight && share.weight >= 0 && share.weight <= 1000 && floor(share.base) == share.base && share.base >= 0 && share.base <= 100000]) && (length((item.capacity == null ? local.default_capacity : item.capacity)) == 0 || length([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : share if share.weight > 0]) > 0) && length([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : share if share.base > 0]) <= 1)]) == 0
    error_message = "services capacity takes whole numbers: weight 0 to 1000, at least one above 0, and base 0 to 100000, only one above 0. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : floor(share.weight) == share.weight && share.weight >= 0 && share.weight <= 1000 && floor(share.base) == share.base && share.base >= 0 && share.base <= 100000]) && (length((item.capacity == null ? local.default_capacity : item.capacity)) == 0 || length([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : share if share.weight > 0]) > 0) && length([for share in values((item.capacity == null ? local.default_capacity : item.capacity)) : share if share.base > 0]) <= 1)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(!item.run_on_every_server || (length([for volume in values(item.volumes) : volume if volume.ebs != null]) == 0 && item.capacity == null && item.release.type == "rolling" && item.copies.min == 1 && item.copies.max == null && !(coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off") && length(item.scaling.schedules) == 0 && item.release.max_healthy == null && coalesce(item.release.min_healthy, 50) < 100 && anytrue([for provider in values(local.capacity_providers) : provider.runs_on == "own_servers"])))]) == 0
    error_message = "services run_on_every_server needs own_servers, and works without ebs volumes, capacity, copies, scaling and max_healthy, only with release.type rolling and min_healthy below 100. For managed_servers use daemons. Invalid: ${join(", ", [for label, item in var.services : label if !(!item.run_on_every_server || (length([for volume in values(item.volumes) : volume if volume.ebs != null]) == 0 && item.capacity == null && item.release.type == "rolling" && item.copies.min == 1 && item.copies.max == null && !(coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off") && length(item.scaling.schedules) == 0 && item.release.max_healthy == null && coalesce(item.release.min_healthy, 50) < 100 && anytrue([for provider in values(local.capacity_providers) : provider.runs_on == "own_servers"])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length((item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids)) >= 1 && length((item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids)) <= 16 && alltrue([for id in(item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids) : can(regex("^subnet-[0-9a-f]{8,17}$", id))]))]) == 0
    error_message = "services need 1 to 16 subnet IDs, in network of the module or of the service. Invalid: ${join(", ", [for label, item in var.services : label if !(length((item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids)) >= 1 && length((item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids)) <= 16 && alltrue([for id in(item.network.subnet_ids == null ? try(var.network.subnet_ids, []) : item.network.subnet_ids) : can(regex("^subnet-[0-9a-f]{8,17}$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length((item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids)) >= 1 && length((item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids)) <= 5 && alltrue([for id in(item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids) : can(regex("^sg-[0-9a-f]{8,17}$", id))]))]) == 0
    error_message = "services need 1 to 5 security group IDs, in network of the module or of the service. Invalid: ${join(", ", [for label, item in var.services : label if !(length((item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids)) >= 1 && length((item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids)) <= 5 && alltrue([for id in(item.network.security_group_ids == null ? try(var.network.security_group_ids, []) : item.network.security_group_ids) : can(regex("^sg-[0-9a-f]{8,17}$", id))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(!item.network.public_ip || (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "fargate")]) == 0
    error_message = "services network.public_ip works only on Fargate. Servers reach the internet through a NAT gateway. Invalid: ${join(", ", [for label, item in var.services : label if !(!item.network.public_ip || (item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "fargate")])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length(item.load_balancers) <= 5 && alltrue([for name, balancer in item.load_balancers : can(regex("^[a-z][a-z0-9_-]{0,62}$", name)) && contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(balancer.port, item.port), 0))) && alltrue([for arn in concat([balancer.target_group_arn], balancer.release[*].other_target_group_arn) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/[A-Za-z0-9-]+/[0-9a-f]+$", arn))])]))]) == 0
    error_message = "services load_balancers take at most 5 entries, each with the ARN of a target group, and a port that a container has: port of the entry, or port of the service. Invalid: ${join(", ", [for label, item in var.services : label if !(length(item.load_balancers) <= 5 && alltrue([for name, balancer in item.load_balancers : can(regex("^[a-z][a-z0-9_-]{0,62}$", name)) && contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(balancer.port, item.port), 0))) && alltrue([for arn in concat([balancer.target_group_arn], balancer.release[*].other_target_group_arn) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/[A-Za-z0-9-]+/[0-9a-f]+$", arn))])]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for balancer in values(item.load_balancers) : balancer.release == null ? true : alltrue([for arn in concat([balancer.release.listener_rule_arn], balancer.release.test_listener_rule_arn[*]) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:(listener-rule/app/[^/]+/[0-9a-f]+/[0-9a-f]+/[0-9a-f]+|listener/net/[^/]+/[0-9a-f]+/[0-9a-f]+)$", arn))])]))]) == 0
    error_message = "services load_balancers release: listener_rule_arn and test_listener_rule_arn must be ARNs of listener rules (application load balancer) or of listeners (network load balancer). Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for balancer in values(item.load_balancers) : balancer.release == null ? true : alltrue([for arn in concat([balancer.release.listener_rule_arn], balancer.release.test_listener_rule_arn[*]) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:(listener-rule/app/[^/]+/[0-9a-f]+/[0-9a-f]+/[0-9a-f]+|listener/net/[^/]+/[0-9a-f]+/[0-9a-f]+)$", arn))])]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.release.type == "rolling" || alltrue([for balancer in values(item.load_balancers) : balancer.release != null]))]) == 0
    error_message = "services with release.type blue_green, canary or linear need release = { other_target_group_arn, listener_rule_arn } in every entry of load_balancers. Invalid: ${join(", ", [for label, item in var.services : label if !(item.release.type == "rolling" || alltrue([for balancer in values(item.load_balancers) : balancer.release != null]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.service_connect == null ? true : item.service_connect.namespace_arn != null || var.cluster.namespace != null || var.existing_cluster != null)]) == 0
    error_message = "services service_connect needs a namespace: set cluster.namespace, or service_connect.namespace_arn. Invalid: ${join(", ", [for label, item in var.services : label if !(item.service_connect == null ? true : item.service_connect.namespace_arn != null || var.cluster.namespace != null || var.existing_cluster != null)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.service_connect == null ? true : (item.service_connect.namespace_arn == null ? true : can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:namespace/ns-[a-z0-9]+$", item.service_connect.namespace_arn))) && alltrue([for name, endpoint in item.service_connect.endpoints : can(regex("^[a-z0-9_][a-z0-9_.-]{0,62}$", name)) && contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(endpoint.port, item.port), 0))) && (endpoint.listen_port == null ? true : endpoint.listen_port >= 1 && endpoint.listen_port <= 65535) && coalesce(endpoint.idle_timeout_seconds, 0) >= 0 && coalesce(endpoint.request_timeout_seconds, 0) >= 0 && (endpoint.idle_timeout_seconds == null && endpoint.request_timeout_seconds == null || anytrue([for container in concat([item], values(item.sidecars)) : try(container.ports[tostring(coalesce(endpoint.port, item.port))].app_protocol != null, false)]))]) && (!item.service_connect.access_logs || item.logs.create))]) == 0
    error_message = "services service_connect takes the ARN of a Cloud Map namespace. endpoints: names of at most 63 lowercase letters, digits, _, . and -, a port that a container has, listen_port 1 to 65535 and timeouts from 0, only for a port with app_protocol. access_logs need logs.create = true. Invalid: ${join(", ", [for label, item in var.services : label if !(item.service_connect == null ? true : (item.service_connect.namespace_arn == null ? true : can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:namespace/ns-[a-z0-9]+$", item.service_connect.namespace_arn))) && alltrue([for name, endpoint in item.service_connect.endpoints : can(regex("^[a-z0-9_][a-z0-9_.-]{0,62}$", name)) && contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(endpoint.port, item.port), 0))) && (endpoint.listen_port == null ? true : endpoint.listen_port >= 1 && endpoint.listen_port <= 65535) && coalesce(endpoint.idle_timeout_seconds, 0) >= 0 && coalesce(endpoint.request_timeout_seconds, 0) >= 0 && (endpoint.idle_timeout_seconds == null && endpoint.request_timeout_seconds == null || anytrue([for container in concat([item], values(item.sidecars)) : try(container.ports[tostring(coalesce(endpoint.port, item.port))].app_protocol != null, false)]))]) && (!item.service_connect.access_logs || item.logs.create))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.service_connect == null ? true : alltrue([for endpoint in values(item.service_connect.endpoints) : endpoint.test_header == null ? true : item.release.type != "rolling" && anytrue([for container in concat([item], values(item.sidecars)) : try(container.ports[tostring(coalesce(endpoint.port, item.port))].app_protocol != null, false)])]))]) == 0
    error_message = "services service_connect test_header needs release.type blue_green, canary or linear, and an app_protocol for the port. Invalid: ${join(", ", [for label, item in var.services : label if !(item.service_connect == null ? true : alltrue([for endpoint in values(item.service_connect.endpoints) : endpoint.test_header == null ? true : item.release.type != "rolling" && anytrue([for container in concat([item], values(item.sidecars)) : try(container.ports[tostring(coalesce(endpoint.port, item.port))].app_protocol != null, false)])]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length(item.vpc_lattice) <= 5 && (length(item.vpc_lattice) == 0 || item.release.type == "rolling") && alltrue([for target in values(item.vpc_lattice) : contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(target.port, item.port), 0))) && can(regex("^arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:targetgroup/tg-[0-9a-z]{17}$", target.target_group_arn))]))]) == 0
    error_message = "services vpc_lattice takes at most 5 entries, each with the ARN of a VPC Lattice target group and a port that a container has, and only release.type rolling: the provider cannot set the second target group yet. Invalid: ${join(", ", [for label, item in var.services : label if !(length(item.vpc_lattice) <= 5 && (length(item.vpc_lattice) == 0 || item.release.type == "rolling") && alltrue([for target in values(item.vpc_lattice) : contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(try(coalesce(target.port, item.port), 0))) && can(regex("^arn:aws[a-z-]*:vpc-lattice:[a-z0-9-]+:[0-9]{12}:targetgroup/tg-[0-9a-z]{17}$", target.target_group_arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.cloud_map == null ? true : item.release.type == "rolling" && can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:service/srv-[a-z0-9]+$", item.cloud_map.registry_arn)) && (item.cloud_map.port == null ? true : contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(item.cloud_map.port))))]) == 0
    error_message = "services cloud_map needs the ARN of a Cloud Map service, srv-..., a port that a container has, and release.type rolling: DNS would give out the old and the new version at the same time. Invalid: ${join(", ", [for label, item in var.services : label if !(item.cloud_map == null ? true : item.release.type == "rolling" && can(regex("^arn:aws[a-z-]*:servicediscovery:[a-z0-9-]+:[0-9]{12}:service/srv-[a-z0-9]+$", item.cloud_map.registry_arn)) && (item.cloud_map.port == null ? true : contains(concat(compact([item.port]), flatten([for container in concat([item], values(item.sidecars)) : keys(container.ports)])), tostring(item.cloud_map.port))))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(floor(item.health_check_grace_seconds) == item.health_check_grace_seconds && item.health_check_grace_seconds >= 0 && item.health_check_grace_seconds <= 2147483647)]) == 0
    error_message = "services health_check_grace_seconds must be a whole number from 0. Invalid: ${join(", ", [for label, item in var.services : label if !(floor(item.health_check_grace_seconds) == item.health_check_grace_seconds && item.health_check_grace_seconds >= 0 && item.health_check_grace_seconds <= 2147483647)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(contains(["terraform", "pipeline"], item.release.managed_by) && contains(keys(local.release_strategies), item.release.type))]) == 0
    error_message = "services release.managed_by must be terraform or pipeline, and release.type rolling, blue_green, canary or linear. Invalid: ${join(", ", [for label, item in var.services : label if !(contains(["terraform", "pipeline"], item.release.managed_by) && contains(keys(local.release_strategies), item.release.type))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(!contains(["canary", "linear"], item.release.type) || length(item.load_balancers) > 0 || length(try(item.service_connect.endpoints, {})) > 0)]) == 0
    error_message = "services release.type canary and linear move requests step by step, so they need load_balancers or service_connect.endpoints. Without them use rolling or blue_green. Invalid: ${join(", ", [for label, item in var.services : label if !(!contains(["canary", "linear"], item.release.type) || length(item.load_balancers) > 0 || length(try(item.service_connect.endpoints, {})) > 0)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.release.canary_percent == null ? true : item.release.type == "canary" && item.release.canary_percent >= 0.1 && item.release.canary_percent <= 100) && (item.release.step_percent == null ? true : item.release.type == "linear" && item.release.step_percent >= 3 && item.release.step_percent <= 100) && (item.release.wait_minutes == null ? true : contains(["canary", "linear"], item.release.type) && floor(item.release.wait_minutes) == item.release.wait_minutes && item.release.wait_minutes >= 0 && item.release.wait_minutes <= 1440) && (item.release.keep_old_minutes == null ? true : item.release.type != "rolling" && floor(item.release.keep_old_minutes) == item.release.keep_old_minutes && item.release.keep_old_minutes >= 0 && item.release.keep_old_minutes <= 1440))]) == 0
    error_message = "services release: canary_percent is 0.1 to 100, only with canary. step_percent is 3 to 100, only with linear. wait_minutes is 0 to 1440, only with canary and linear. keep_old_minutes is 0 to 1440, not with rolling. Invalid: ${join(", ", [for label, item in var.services : label if !((item.release.canary_percent == null ? true : item.release.type == "canary" && item.release.canary_percent >= 0.1 && item.release.canary_percent <= 100) && (item.release.step_percent == null ? true : item.release.type == "linear" && item.release.step_percent >= 3 && item.release.step_percent <= 100) && (item.release.wait_minutes == null ? true : contains(["canary", "linear"], item.release.type) && floor(item.release.wait_minutes) == item.release.wait_minutes && item.release.wait_minutes >= 0 && item.release.wait_minutes <= 1440) && (item.release.keep_old_minutes == null ? true : item.release.type != "rolling" && floor(item.release.keep_old_minutes) == item.release.keep_old_minutes && item.release.keep_old_minutes >= 0 && item.release.keep_old_minutes <= 1440))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.release.type == "rolling" || (item.release.min_healthy == null && item.release.max_healthy == null)) && coalesce(item.release.min_healthy, 100) >= 0 && coalesce(item.release.min_healthy, 100) <= 100 && coalesce(item.release.max_healthy, 200) >= 100 && coalesce(item.release.max_healthy, 200) <= 200 && (coalesce(item.release.min_healthy, 100) < 100 || coalesce(item.release.max_healthy, 200) > 100))]) == 0
    error_message = "services release.min_healthy must be 0 to 100 and max_healthy 100 to 200, not both 100, and only with type rolling. Invalid: ${join(", ", [for label, item in var.services : label if !((item.release.type == "rolling" || (item.release.min_healthy == null && item.release.max_healthy == null)) && coalesce(item.release.min_healthy, 100) >= 0 && coalesce(item.release.min_healthy, 100) <= 100 && coalesce(item.release.max_healthy, 200) >= 100 && coalesce(item.release.max_healthy, 200) <= 200 && (coalesce(item.release.min_healthy, 100) < 100 || coalesce(item.release.max_healthy, 200) > 100))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.run_on_every_server || item.release.type != "rolling" || floor(max(item.copies.min, 1) * coalesce(item.release.max_healthy, 200) / 100) > max(item.copies.min, 1) || ceil(max(item.copies.min, 1) * coalesce(item.release.min_healthy, 100) / 100) < max(item.copies.min, 1))]) == 0
    error_message = "services release.min_healthy and max_healthy leave a release no room to start or stop a copy. With one copy set max_healthy = 200 or min_healthy = 0, or raise copies.min. Invalid: ${join(", ", [for label, item in var.services : label if !(item.run_on_every_server || item.release.type != "rolling" || floor(max(item.copies.min, 1) * coalesce(item.release.max_healthy, 200) / 100) > max(item.copies.min, 1) || ceil(max(item.copies.min, 1) * coalesce(item.release.min_healthy, 100) / 100) < max(item.copies.min, 1))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for name in item.release.alarm_names : length(name) >= 1 && length(name) <= 255 && !startswith(name, "arn:")]))]) == 0
    error_message = "services release.alarm_names must be names of CloudWatch alarms, not ARNs. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for name in item.release.alarm_names : length(name) >= 1 && length(name) <= 255 && !startswith(name, "arn:")]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((length(item.release.hooks) == 0 || item.release.type != "rolling") && alltrue([for hook in values(item.release.hooks) : length(hook.stages) > 0 && length(distinct(hook.stages)) == length(hook.stages) && length(setsubtract(hook.stages, keys(local.hook_stages))) == 0 && (hook.pause == null || length(setintersection(hook.stages, ["during_test_traffic", "during_traffic"])) == 0)]))]) == 0
    error_message = "services release.hooks need type blue_green, canary or linear. stages: ${join(", ", keys(local.hook_stages))}. A pause cannot be in during_test_traffic and during_traffic. Invalid: ${join(", ", [for label, item in var.services : label if !((length(item.release.hooks) == 0 || item.release.type != "rolling") && alltrue([for hook in values(item.release.hooks) : length(hook.stages) > 0 && length(distinct(hook.stages)) == length(hook.stages) && length(setsubtract(hook.stages, keys(local.hook_stages))) == 0 && (hook.pause == null || length(setintersection(hook.stages, ["during_test_traffic", "during_traffic"])) == 0)]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for hook in values(item.release.hooks) : hook.pause == null ? can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", hook.lambda_arn)) : hook.lambda_arn == null && length(hook.details) == 0 && floor(hook.pause.timeout_minutes) == hook.pause.timeout_minutes && hook.pause.timeout_minutes >= 1 && hook.pause.timeout_minutes <= 20160 && contains(["rollback", "continue"], hook.pause.on_timeout)]) && length([for hook in values(item.release.hooks) : hook if hook.pause != null]) <= 10 && length([for hook in values(item.release.hooks) : hook if hook.pause == null]) <= 10)]) == 0
    error_message = "services release.hooks need the ARN of a function in lambda_arn, or pause with timeout_minutes from 1 to 20160 and on_timeout rollback or continue, not both. details are only for a function. At most 10 of each kind. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for hook in values(item.release.hooks) : hook.pause == null ? can(regex("^arn:aws[a-z-]*:lambda:[a-z0-9-]+:[0-9]{12}:function:[A-Za-z0-9_-]+(:[A-Za-z0-9_$-]+)?$", hook.lambda_arn)) : hook.lambda_arn == null && length(hook.details) == 0 && floor(hook.pause.timeout_minutes) == hook.pause.timeout_minutes && hook.pause.timeout_minutes >= 1 && hook.pause.timeout_minutes <= 20160 && contains(["rollback", "continue"], hook.pause.on_timeout)]) && length([for hook in values(item.release.hooks) : hook if hook.pause != null]) <= 10 && length([for hook in values(item.release.hooks) : hook if hook.pause == null]) <= 10)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(floor(item.copies.min) == item.copies.min && item.copies.min >= 0 && (item.copies.max == null ? true : floor(item.copies.max) == item.copies.max && item.copies.max >= item.copies.min))]) == 0
    error_message = "services copies.min must be a whole number from 0, and max a whole number that is not below min. Invalid: ${join(", ", [for label, item in var.services : label if !(floor(item.copies.min) == item.copies.min && item.copies.min >= 0 && (item.copies.max == null ? true : floor(item.copies.max) == item.copies.max && item.copies.max >= item.copies.min))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.copies.min > 0 || coalesce(item.copies.max, 0) == 0 || item.scaling.queue != null || length(item.scaling.schedules) > 0)]) == 0
    error_message = "services copies.min = 0 needs scaling.queue or scaling.schedules: without a running copy there is no CPU, memory or request number that could start one. Invalid: ${join(", ", [for label, item in var.services : label if !(item.copies.min > 0 || coalesce(item.copies.max, 0) == 0 || item.scaling.queue != null || length(item.scaling.schedules) > 0)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min])) || !(coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off"))]) == 0
    error_message = "services scaling by cpu, memory, requests, queue and forecast needs copies.max above copies.min, or a schedule with max above min. Invalid: ${join(", ", [for label, item in var.services : label if !((coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min])) || !(coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off"))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(!(coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min])) || item.scaling.cpu == null || (coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off") || length(item.scaling.schedules) > 0)]) == 0
    error_message = "services copies.max is above copies.min, but nothing in scaling is on, so the number would never change. Set cpu, memory, requests, queue or schedules, or leave out copies.max. Invalid: ${join(", ", [for label, item in var.services : label if !(!(coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min])) || item.scaling.cpu == null || (coalesce(item.scaling.cpu, 0) > 0 || item.scaling.memory > 0 || item.scaling.requests != null || item.scaling.queue != null || item.scaling.forecast != "off") || length(item.scaling.schedules) > 0)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(coalesce(item.scaling.cpu, 0) >= 0 && coalesce(item.scaling.cpu, 0) <= 100 && item.scaling.memory >= 0 && item.scaling.memory <= 100 && contains(["off", "watch", "on"], item.scaling.forecast) && (item.scaling.forecast == "off" || (item.scaling.cpu == null ? item.scaling.memory == 0 && item.scaling.requests == null && item.scaling.queue == null : item.scaling.cpu > 0)))]) == 0
    error_message = "services scaling.cpu and scaling.memory must be 1 to 100, or 0 for off. forecast must be off, watch or on, and needs cpu above 0. Invalid: ${join(", ", [for label, item in var.services : label if !(coalesce(item.scaling.cpu, 0) >= 0 && coalesce(item.scaling.cpu, 0) <= 100 && item.scaling.memory >= 0 && item.scaling.memory <= 100 && contains(["off", "watch", "on"], item.scaling.forecast) && (item.scaling.forecast == "off" || (item.scaling.cpu == null ? item.scaling.memory == 0 && item.scaling.requests == null && item.scaling.queue == null : item.scaling.cpu > 0)))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.scaling.requests == null ? true : item.scaling.requests.per_copy > 0 && can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/[A-Za-z0-9-]+/[0-9a-f]+$", item.scaling.requests.load_balancer_arn)) && (item.scaling.requests.load_balancer == null ? length(item.load_balancers) == 1 : contains(keys(item.load_balancers), coalesce(item.scaling.requests.load_balancer, "none"))))]) == 0
    error_message = "services scaling.requests needs per_copy above 0, the ARN of an application load balancer, and load_balancer, a label in load_balancers, when there is more than one. Invalid: ${join(", ", [for label, item in var.services : label if !(item.scaling.requests == null ? true : item.scaling.requests.per_copy > 0 && can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/[A-Za-z0-9-]+/[0-9a-f]+$", item.scaling.requests.load_balancer_arn)) && (item.scaling.requests.load_balancer == null ? length(item.load_balancers) == 1 : contains(keys(item.load_balancers), coalesce(item.scaling.requests.load_balancer, "none"))))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.scaling.requests == null ? true : item.release.type == "rolling" && alltrue([for balancer in values(item.load_balancers) : balancer.release == null]))]) == 0
    error_message = "services scaling.requests works only with release.type rolling and without release in load_balancers: the target group in use changes with each release, and AWS does not support this number then. Use cpu, memory or queue. Invalid: ${join(", ", [for label, item in var.services : label if !(item.scaling.requests == null ? true : item.release.type == "rolling" && alltrue([for balancer in values(item.load_balancers) : balancer.release == null]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.scaling.queue == null ? true : item.scaling.queue.messages_per_copy > 0 && can(regex("^[A-Za-z0-9_-]{1,80}([.]fifo)?$", item.scaling.queue.name)) && (var.existing_cluster != null || var.cluster.container_insights != "off"))]) == 0
    error_message = "services scaling.queue needs the name of an SQS queue, not its ARN or URL, messages_per_copy above 0, and cluster.container_insights basic or enhanced (paid): the number of running copies comes from there. Invalid: ${join(", ", [for label, item in var.services : label if !(item.scaling.queue == null ? true : item.scaling.queue.messages_per_copy > 0 && can(regex("^[A-Za-z0-9_-]{1,80}([.]fifo)?$", item.scaling.queue.name)) && (var.existing_cluster != null || var.cluster.container_insights != "off"))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for name, schedule in item.scaling.schedules : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", name)) && length(name) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", schedule.expression)) && can(regex("^[A-Za-z0-9_+/-]+$", schedule.timezone)) && floor(schedule.min) == schedule.min && floor(schedule.max) == schedule.max && schedule.min >= 0 && schedule.min <= schedule.max]))]) == 0
    error_message = "services scaling.schedules labels are lowercase letters, digits and single -, at most 64. expression must be cron(...) with 6 fields, rate(...) or at(...), timezone a name such as Europe/Berlin, and min and max whole numbers from 0, with min not above max. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for name, schedule in item.scaling.schedules : can(regex("^[a-z0-9]+(-[a-z0-9]+)*$", name)) && length(name) <= 64 && can(regex("^(cron|rate|at)[(].+[)]$", schedule.expression)) && can(regex("^[A-Za-z0-9_+/-]+$", schedule.timezone)) && floor(schedule.min) == schedule.min && floor(schedule.max) == schedule.max && schedule.min >= 0 && schedule.min <= schedule.max]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for seconds in [item.scaling.wait_after_adding_seconds, item.scaling.wait_after_removing_seconds] : floor(seconds) == seconds && seconds >= 0 && seconds <= 3600]))]) == 0
    error_message = "services scaling.wait_after_adding_seconds and wait_after_removing_seconds must be whole numbers from 0 to 3600. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for seconds in [item.scaling.wait_after_adding_seconds, item.scaling.wait_after_removing_seconds] : floor(seconds) == seconds && seconds >= 0 && seconds <= 3600]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.placement.pack_by == null && length(item.placement.only_on) == 0) || ((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "own_servers" && (item.placement.pack_by == null ? true : contains(["cpu", "memory"], item.placement.pack_by) && !item.run_on_every_server) && length(item.placement.only_on) <= 10 && alltrue([for rule in item.placement.only_on : length(trimspace(rule)) > 0 && length(rule) <= 2000])))]) == 0
    error_message = "services placement works only on own_servers. pack_by must be cpu or memory, and not with run_on_every_server. only_on takes at most 10 rules, such as attribute:ecs.instance-type =~ m7g.*. Invalid: ${join(", ", [for label, item in var.services : label if !((item.placement.pack_by == null && length(item.placement.only_on) == 0) || ((item.run_on_every_server ? "own_servers" : lookup(local.capacity_kinds, try(keys((item.capacity == null ? local.default_capacity : item.capacity))[0], "fargate"), "fargate")) == "own_servers" && (item.placement.pack_by == null ? true : contains(["cpu", "memory"], item.placement.pack_by) && !item.run_on_every_server) && length(item.placement.only_on) <= 10 && alltrue([for rule in item.placement.only_on : length(trimspace(rule)) > 0 && length(rule) <= 2000])))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((item.scaling.forecast_lead_seconds == 300 || item.scaling.forecast != "off") && floor(item.scaling.forecast_lead_seconds) == item.scaling.forecast_lead_seconds && item.scaling.forecast_lead_seconds >= 1 && item.scaling.forecast_lead_seconds <= 3600)]) == 0
    error_message = "services scaling.forecast_lead_seconds must be a whole number from 1 to 3600, and needs forecast. Invalid: ${join(", ", [for label, item in var.services : label if !((item.scaling.forecast_lead_seconds == 300 || item.scaling.forecast != "off") && floor(item.scaling.forecast_lead_seconds) == item.scaling.forecast_lead_seconds && item.scaling.forecast_lead_seconds >= 1 && item.scaling.forecast_lead_seconds <= 3600)])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !((!item.scaling.only_add || (coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min]))) && !(item.scaling.paused && item.run_on_every_server))]) == 0
    error_message = "services scaling.only_add needs copies.max above copies.min, or a schedule with max above min. scaling.paused does nothing with run_on_every_server. Invalid: ${join(", ", [for label, item in var.services : label if !((!item.scaling.only_add || (coalesce(item.copies.max, item.copies.min) > item.copies.min || anytrue([for schedule in values(item.scaling.schedules) : schedule.max > schedule.min]))) && !(item.scaling.paused && item.run_on_every_server))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for schedule in values(item.scaling.schedules) : alltrue([for time in compact([schedule.start_time, schedule.end_time]) : can(timeadd(time, "0s"))]) && (schedule.start_time == null || schedule.end_time == null ? true : try(timecmp(schedule.start_time, schedule.end_time) < 0, false))]))]) == 0
    error_message = "services scaling.schedules start_time and end_time look like 2027-01-31T00:00:00Z, and end_time is after start_time. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for schedule in values(item.scaling.schedules) : alltrue([for time in compact([schedule.start_time, schedule.end_time]) : can(timeadd(time, "0s"))]) && (schedule.start_time == null || schedule.end_time == null ? true : try(timecmp(schedule.start_time, schedule.end_time) < 0, false))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for role in concat(item.role[*], item.execution_role[*], item.infrastructure_role[*]) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))]) && (item.role == null || (length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0)) && (item.execution_role == null || length(item.execution_policy_arns) == 0) && (length(item.infrastructure_policy_arns) == 0 || (item.infrastructure_role == null && (length(item.vpc_lattice) > 0 || anytrue(concat([for volume in values(item.volumes) : volume.ebs != null], [for balancer in values(item.load_balancers) : balancer.release != null], [for hook in values(item.release.hooks) : hook.pause == null]))))))]) == 0
    error_message = "services role, execution_role and infrastructure_role need the arn of an IAM role, and then take no more policies. infrastructure_policy_arns need an ebs volume, release in load_balancers, vpc_lattice or a hook with a function. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for role in concat(item.role[*], item.execution_role[*], item.infrastructure_role[*]) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", role.arn))]) && (item.role == null || (length(item.managed_policy_arns) == 0 && length(item.inline_policies) == 0)) && (item.execution_role == null || length(item.execution_policy_arns) == 0) && (length(item.infrastructure_policy_arns) == 0 || (item.infrastructure_role == null && (length(item.vpc_lattice) > 0 || anytrue(concat([for volume in values(item.volumes) : volume.ebs != null], [for balancer in values(item.load_balancers) : balancer.release != null], [for hook in values(item.release.hooks) : hook.pause == null]))))))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(alltrue([for arn in concat(item.managed_policy_arns, item.execution_policy_arns, item.infrastructure_policy_arns) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for name in keys(item.inline_policies) : can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", name)) && name != "module"]))]) == 0
    error_message = "services managed_policy_arns, execution_policy_arns and infrastructure_policy_arns must be ARNs of IAM policies. inline_policies names take at most 128 letters, digits and +=,.@_-, and must not be module. Invalid: ${join(", ", [for label, item in var.services : label if !(alltrue([for arn in concat(item.managed_policy_arns, item.execution_policy_arns, item.infrastructure_policy_arns) : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]) && alltrue([for name in keys(item.inline_policies) : can(regex("^[A-Za-z0-9+=,.@_-]{1,128}$", name)) && name != "module"]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(item.deployer == null ? true : item.release.managed_by == "pipeline" && length(item.deployer.principal_arns) > 0 && alltrue([for arn in values(item.deployer.principal_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))]) && alltrue([for arn in values(item.deployer.repository_arns) : can(regex("^arn:aws[a-z-]*:ecr:[a-z0-9-]+:[0-9]{12}:repository/[a-z0-9._/-]+$", arn))]) && alltrue([for arn in item.deployer.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]))]) == 0
    error_message = "services deployer needs release.managed_by = pipeline, because the next apply would undo its releases otherwise. principal_arns: at least one label with the exact ARN of a role, without *. repository_arns: ARNs of ECR repositories. managed_policy_arns: ARNs of IAM policies. Invalid: ${join(", ", [for label, item in var.services : label if !(item.deployer == null ? true : item.release.managed_by == "pipeline" && length(item.deployer.principal_arns) > 0 && alltrue([for arn in values(item.deployer.principal_arns) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/[A-Za-z0-9+=,.@_/-]+$", arn))]) && alltrue([for arn in values(item.deployer.repository_arns) : can(regex("^arn:aws[a-z-]*:ecr:[a-z0-9-]+:[0-9]{12}:repository/[a-z0-9._/-]+$", arn))]) && alltrue([for arn in item.deployer.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(!item.shell_access || anytrue([for container in concat([item], values(item.sidecars)) : !container.read_only]))]) == 0
    error_message = "services shell_access needs a container with read_only = false: AWS cannot open a shell in a container that cannot write to its disk. Invalid: ${join(", ", [for label, item in var.services : label if !(!item.shell_access || anytrue([for container in concat([item], values(item.sidecars)) : !container.read_only]))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], item.logs.retention_in_days))]) == 0
    error_message = "services logs.retention_in_days must be a value that CloudWatch Logs offers, such as 3, 7, 14, 30, 90 or 365. Invalid: ${join(", ", [for label, item in var.services : label if !(contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], item.logs.retention_in_days))])}."
  }

  validation {
    condition     = length([for label, item in var.services : label if !(length(merge(var.tags, item.tags)) <= 46 && alltrue([for key in keys(item.tags) : !startswith(lower(key), "aws:")]))]) == 0
    error_message = "services tags allow at most 46 entries together with tags of the module, and no key that starts with aws:. Invalid: ${join(", ", [for label, item in var.services : label if !(length(merge(var.tags, item.tags)) <= 46 && alltrue([for key in keys(item.tags) : !startswith(lower(key), "aws:")]))])}."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys of each service: <service>_cpu and <service>_memory (90 percent for 15 minutes), <service>_volume_space (80 percent, with an ebs volume) and <service>_running_copies, only with an entry in thresholds: fewer running copies than that; it needs container_insights. Keys of servers and daemons: see the README. disabled skips single keys, thresholds changes them."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.existing_cluster != null || var.cluster.container_insights != "off" || length([for key in keys(var.alarms.thresholds) : key if endswith(key, "_running_copies")]) == 0
    error_message = "alarms.thresholds <service>_running_copies needs cluster.container_insights basic or enhanced (paid): without it the alarm fires all the time."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or the ARN of an SNS topic. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }

  validation {
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}

variable "alerts" {
  description = "Messages by label, to an SNS topic that allows events.amazonaws.com. events of services: release_failed, start_failed (AWS cannot start copies), release_started, release_done, release_waiting (a pause in hooks waits for you), hook_failed, copy_crashed and spot_stopped. events of servers and daemons: see the README. Without events: release_failed, start_failed and all of servers and daemons. services: only these, and nothing of servers and daemons; all when null. enabled = false pauses it."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string))
    services      = optional(set(string))
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, item in var.alerts : label if !can(regex("^[a-z][a-z0-9-]{0,17}$", label))]) == 0
    error_message = "alerts labels start with a lowercase letter and have at most 18 lowercase letters, digits and -. Invalid: ${join(", ", [for label, item in var.alerts : label if !can(regex("^[a-z][a-z0-9-]{0,17}$", label))])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn))]) == 0
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic. Invalid: ${join(", ", [for label, item in var.alerts : label if !can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", item.sns_topic_arn))])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !(item.services == null ? true : length(item.services) > 0 && length(setsubtract(item.services, keys(var.services))) == 0)]) == 0
    error_message = "alerts services must be labels of services. Invalid: ${join(", ", [for label, item in var.alerts : label if !(item.services == null ? true : length(item.services) > 0 && length(setsubtract(item.services, keys(var.services))) == 0)])}."
  }

  validation {
    condition     = length([for label, item in var.alerts : label if !(length(concat(length(var.services) > 0 ? local.service_alert_events : [], item.services == null ? keys(local.cluster_alert_patterns) : [])) > 0 && (item.events == null ? true : length(item.events) > 0 && length(setsubtract(item.events, concat(length(var.services) > 0 ? local.service_alert_events : [], item.services == null ? keys(local.cluster_alert_patterns) : []))) == 0))]) == 0
    error_message = "alerts events must fit to what the module has. Services: ${join(", ", local.service_alert_events)}. Servers and daemons, only without services in the alert: ${join(", ", keys(local.cluster_alert_patterns))}. Got ${jsonencode({ for label, item in var.alerts : label => item.events })}."
  }
}
