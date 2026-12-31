variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change replaces the servers."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application must be non-empty and have only letters, digits, _ and -. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. A change replaces the servers."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 100
    error_message = "<application>-<environment>-<name> must be at most 100 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags, also for the servers, disks and network cards. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 and the module adds 4). Got ${length(var.tags)}."
  }

  validation {
    condition     = length([for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)]) == 0
    error_message = "tags keys must be 1 to 128 characters and must not start with aws:, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if startswith(lower(key), "aws:") || length(key) > 128 || try(length(value) > 256, true)])}."
  }
}

variable "single" {
  description = "One server without a launch template. Set this or group. subnet_id: where it runs. private_ip: its address, which AWS picks when null and which stays when the server is replaced. elastic_ip: {} makes a fixed public address, existing = { allocation_id } uses yours. network_cards: more cards by label, each with an index from 1. source_dest_check = false is for a router or NAT. termination_protection must be false before anything replaces or destroys the server. recovery moves it to healthy hardware. final_snapshots keeps a snapshot of each data disk that Terraform deletes. replace_on_user_data makes a new server when user_data changes, otherwise it only restarts. schedule: start and stop as cron(...) of EventBridge Scheduler. elastic_ip.ipam_pool_id takes the new address from your pool of network/ipam. stop_protection refuses to stop or end the server, and does not work with schedule.stop."
  type = object({
    subnet_id  = string
    private_ip = optional(string, null)
    elastic_ip = optional(object({
      existing     = optional(object({ allocation_id = string }), null)
      ipam_pool_id = optional(string, null)
    }), null)
    network_cards = optional(map(object({
      index              = number
      subnet_id          = string
      security_group_ids = list(string)
      private_ip         = optional(string, null)
    })), {})
    source_dest_check      = optional(bool, true)
    termination_protection = optional(bool, true)
    stop_protection        = optional(bool, false)
    recovery               = optional(bool, true)
    final_snapshots        = optional(bool, true)
    replace_on_user_data   = optional(bool, false)
    schedule = optional(object({
      start    = optional(string, null)
      stop     = optional(string, null)
      timezone = optional(string, "UTC")
    }), null)
  })
  default = null

  validation {
    condition     = (var.single == null) != (var.group == null)
    error_message = "Set exactly one of single (one server) and group (Auto Scaling)."
  }

  validation {
    condition     = var.single == null ? true : can(regex("^subnet-[0-9a-f]{8,17}$", var.single.subnet_id))
    error_message = "single.subnet_id must be a subnet ID. Got \"${try(var.single.subnet_id, "null")}\"."
  }

  validation {
    condition     = var.single == null ? true : length([for address in concat([var.single.private_ip], [for card in values(var.single.network_cards) : card.private_ip]) : address if address != null && !can(cidrnetmask("${address}/32"))]) == 0
    error_message = "private_ip in single and in single.network_cards must be an IPv4 address such as 10.0.1.10."
  }

  validation {
    condition     = try(var.single.elastic_ip.existing, null) == null ? true : can(regex("^eipalloc-[0-9a-f]{8,17}$", var.single.elastic_ip.existing.allocation_id))
    error_message = "single.elastic_ip.existing.allocation_id must be the ID of an Elastic IP, eipalloc-..., or null for a new one."
  }

  validation {
    condition     = try(var.single.elastic_ip.ipam_pool_id, null) == null ? true : can(regex("^ipam-pool-[0-9a-f]+$", var.single.elastic_ip.ipam_pool_id)) && var.single.elastic_ip.existing == null
    error_message = "single.elastic_ip.ipam_pool_id must be ipam-pool-..., and cannot be used with existing."
  }

  validation {
    condition     = var.single == null ? true : !var.single.stop_protection || try(var.single.schedule.stop, null) == null
    error_message = "single.stop_protection = true does not work with schedule.stop, because the schedule could not stop the server."
  }

  validation {
    condition     = var.single == null ? true : length([for label, card in var.single.network_cards : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)) && try(floor(card.index) == card.index && card.index >= 1 && card.index <= 15, false) && can(regex("^subnet-[0-9a-f]{8,17}$", card.subnet_id)) && length(card.security_group_ids) >= 1 && length(card.security_group_ids) <= 16)]) == 0
    error_message = "single.network_cards needs labels of lowercase letters, digits and -, an index of 1 to 15, a subnet_id and 1 to 16 security_group_ids. Invalid: ${join(", ", [for label, card in try(var.single.network_cards, {}) : label if !(can(regex("^[a-z][a-z0-9-]{0,30}$", label)) && try(floor(card.index) == card.index && card.index >= 1 && card.index <= 15, false) && can(regex("^subnet-[0-9a-f]{8,17}$", card.subnet_id)) && length(card.security_group_ids) >= 1 && length(card.security_group_ids) <= 16)])}."
  }

  validation {
    condition     = var.single == null ? true : length(distinct([for card in values(var.single.network_cards) : card.index])) == length(var.single.network_cards)
    error_message = "single.network_cards needs a different index for each card."
  }

  validation {
    condition     = try(var.single.schedule, null) == null ? true : length(compact([var.single.schedule.start, var.single.schedule.stop])) > 0 && alltrue([for expression in compact([var.single.schedule.start, var.single.schedule.stop]) : can(regex("^cron\\(\\S+( \\S+){5}\\)$", expression))])
    error_message = "single.schedule needs start, stop or both, each as cron(...) with 6 fields, such as cron(0 19 ? * MON-FRI *)."
  }
}

variable "group" {
  description = "Servers in an Auto Scaling group with a launch template. Set this or single. subnet_ids: in at least two zones, except with one_zone. min_size is 1: when the one server fails, the app is down until a new one runs, and 2 or more turns high availability on. desired_size null leaves the number to the scaling. other_instance_types may be used too, in this order. public_ips gives each server a changing public address. warmup_seconds: how long a new server needs before it counts. max_age_days replaces older servers, 0 is off. scale_in_protection keeps servers when the group shrinks. termination_policies: which server goes first. wait_for_capacity: how long Terraform waits for healthy servers, 0 does not wait. bandwidth_weighting gives more of the bandwidth to the network (vpc-1) or the disks (ebs-1). license_arns count the servers in License Manager. suspended_processes pauses parts of the group while you look for a problem. on_abandoned_hook = retain keeps a server whose terminate hook ends with ABANDON, until you end it by hand, and terminate turns that off again."
  type = object({
    subnet_ids           = list(string)
    one_zone             = optional(bool, false)
    min_size             = optional(number, 1)
    max_size             = optional(number, 4)
    desired_size         = optional(number, null)
    other_instance_types = optional(list(string), [])
    public_ips           = optional(bool, false)
    health_check_grace   = optional(number, 300)
    warmup_seconds       = optional(number, 120)
    max_age_days         = optional(number, 0)
    scale_in_protection  = optional(bool, false)
    termination_policies = optional(list(string), [])
    wait_for_capacity    = optional(string, "10m")
    bandwidth_weighting  = optional(string, null)
    license_arns         = optional(list(string), [])
    suspended_processes  = optional(set(string), [])
    on_abandoned_hook    = optional(string, null)
  })
  default = null

  validation {
    condition     = var.group == null ? true : length(var.group.subnet_ids) >= (var.group.one_zone ? 1 : 2) && alltrue([for id in var.group.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "group.subnet_ids needs at least two subnet IDs, or one with one_zone = true."
  }

  validation {
    condition     = var.group == null ? true : try(floor(var.group.min_size) == var.group.min_size && floor(var.group.max_size) == var.group.max_size && var.group.min_size >= 0 && var.group.max_size >= 1 && var.group.min_size <= var.group.max_size, false)
    error_message = "group.min_size and max_size must be whole numbers, min_size from 0 and not above max_size. Got ${try(var.group.min_size, "null")} and ${try(var.group.max_size, "null")}."
  }

  validation {
    condition     = try(var.group.desired_size, null) == null ? true : var.group.desired_size >= var.group.min_size && var.group.desired_size <= var.group.max_size
    error_message = "group.desired_size must be null or between min_size and max_size. Got ${try(coalesce(var.group.desired_size, "null"), "null")}."
  }

  validation {
    condition     = var.group == null ? true : length(distinct(concat([var.instance_type], var.group.other_instance_types))) == length(var.group.other_instance_types) + 1 && length(var.group.other_instance_types) <= 39 && alltrue([for type in var.group.other_instance_types : can(regex("^[a-z0-9-]+\\.[a-z0-9-]+$", type))])
    error_message = "group.other_instance_types takes up to 39 different types, without instance_type itself."
  }

  validation {
    condition     = var.group == null ? true : var.group.health_check_grace >= 0 && var.group.warmup_seconds >= 0 && var.group.warmup_seconds <= 3600
    error_message = "group.health_check_grace must be 0 or more, and warmup_seconds 0 to 3600."
  }

  validation {
    condition     = var.group == null ? true : var.group.max_age_days == 0 || try(floor(var.group.max_age_days) == var.group.max_age_days && var.group.max_age_days >= 1 && var.group.max_age_days <= 365, false)
    error_message = "group.max_age_days must be 0 for off, or 1 to 365. Got ${try(var.group.max_age_days, "null")}."
  }

  validation {
    condition     = var.group == null ? true : length(setsubtract(var.group.termination_policies, ["AllocationStrategy", "ClosestToNextInstanceHour", "Default", "NewestInstance", "OldestInstance", "OldestLaunchTemplate"])) == 0
    error_message = "group.termination_policies allows AllocationStrategy, ClosestToNextInstanceHour, Default, NewestInstance, OldestInstance and OldestLaunchTemplate."
  }

  validation {
    condition     = var.group == null ? true : can(regex("^(0|[0-9]+(s|m|h))$", var.group.wait_for_capacity))
    error_message = "group.wait_for_capacity must be 0 or a time such as 10m. Got \"${try(var.group.wait_for_capacity, "null")}\"."
  }

  validation {
    condition     = try(var.group.bandwidth_weighting, null) == null ? true : contains(["default", "vpc-1", "ebs-1"], var.group.bandwidth_weighting)
    error_message = "group.bandwidth_weighting must be null, default, vpc-1 or ebs-1. Got \"${try(coalesce(var.group.bandwidth_weighting, "null"), "null")}\"."
  }

  validation {
    condition     = var.group == null ? true : alltrue([for arn in var.group.license_arns : can(regex("^arn:aws[a-z-]*:license-manager:[a-z0-9-]+:[0-9]{12}:license-configuration:lic-[0-9a-f]+$", arn))])
    error_message = "group.license_arns must be ARNs of license configurations, from license_arns of management/license-manager."
  }

  validation {
    condition     = var.group == null ? true : length(setsubtract(var.group.suspended_processes, ["AddToLoadBalancer", "AlarmNotification", "AZRebalance", "HealthCheck", "InstanceRefresh", "ReplaceUnhealthy", "ScheduledActions"])) == 0
    error_message = "group.suspended_processes allows AddToLoadBalancer, AlarmNotification, AZRebalance, HealthCheck, InstanceRefresh, ReplaceUnhealthy and ScheduledActions. Without Launch or Terminate the group cannot work."
  }

  validation {
    condition     = try(var.group.on_abandoned_hook, null) == null ? true : contains(["retain", "terminate"], var.group.on_abandoned_hook)
    error_message = "group.on_abandoned_hook must be null, retain or terminate. Got \"${try(coalesce(var.group.on_abandoned_hook, "null"), "null")}\"."
  }
}

variable "instance_type" {
  description = "Size of the server, such as t4g.small. A change restarts a single server, and replaces the servers of a group step by step. A change between Intel or AMD and ARM replaces a single server."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+\\.[a-z0-9-]+$", var.instance_type))
    error_message = "instance_type must be a type such as t4g.small. Got \"${var.instance_type}\"."
  }
}

variable "image" {
  description = "Image of the servers. {} is the newest Amazon Linux 2023 for the processor of instance_type. id is your AMI, ssm_parameter_name a public or own parameter that holds an AMI ID, and owner_id the account that shares the AMI with you. A single server keeps its image until you change this input. A group follows new images. id must be known at plan: text or a data source, not an image that the same apply makes."
  type = object({
    id                 = optional(string, null)
    ssm_parameter_name = optional(string, null)
    owner_id           = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length([for value in [var.image.id, var.image.ssm_parameter_name] : value if value != null]) <= 1
    error_message = "image takes id or ssm_parameter_name, not both."
  }

  validation {
    condition     = var.image.id == null ? true : can(regex("^ami-[0-9a-f]{8,17}$", var.image.id))
    error_message = "image.id must be an AMI ID, ami-... Got \"${coalesce(var.image.id, "null")}\"."
  }

  validation {
    condition     = var.image.ssm_parameter_name == null ? true : can(regex("^/[A-Za-z0-9_./-]+$", var.image.ssm_parameter_name))
    error_message = "image.ssm_parameter_name must be a path such as /aws/service/... Got \"${coalesce(var.image.ssm_parameter_name, "null")}\"."
  }

  validation {
    condition     = var.image.owner_id == null ? true : can(regex("^[0-9]{12}$", var.image.owner_id))
    error_message = "image.owner_id must be an account ID of 12 digits. Got \"${coalesce(var.image.owner_id, "null")}\"."
  }
}

variable "user_data" {
  description = "Script for the first start, as plain text, at most 16 KB. Never put a secret in it: everybody who may read the server settings can see it."
  type        = string
  default     = null

  validation {
    condition     = var.user_data == null ? true : length(base64encode(var.user_data)) <= 21848
    error_message = "user_data must be at most 16 KB. Put a longer script in S3 and load it from here."
  }
}

variable "key_name" {
  description = "Name of an existing SSH key pair. Null or empty for none. The module never makes a key. A change replaces a single server."
  type        = string
  default     = null

  validation {
    condition     = var.key_name == null ? true : length(var.key_name) <= 255
    error_message = "key_name must be at most 255 characters."
  }
}

variable "security_group_ids" {
  description = "1 to 16 security groups of the servers. AWS allows 5 for each network card until you raise the quota. Create them with network/security-group."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) >= 1 && length(var.security_group_ids) <= 16 && alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids needs 1 to 16 security group IDs, sg-..."
  }
}

variable "target_group_arns" {
  description = "Target groups of a load balancer that send traffic to the servers, by your own label. They need target_type instance. From target_group_arns of network/load-balancer."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length([for label, arn in var.target_group_arns : label if !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/[A-Za-z0-9-]+/[0-9a-f]+$", arn))]) == 0
    error_message = "target_group_arns must be ARNs of target groups. Invalid: ${join(", ", [for label, arn in var.target_group_arns : label if !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/[A-Za-z0-9-]+/[0-9a-f]+$", arn))])}."
  }
}

variable "role" {
  description = "Your own IAM role for the servers, as { arn }. It must trust ec2.amazonaws.com. Null makes a role."
  type = object({
    arn = string
  })
  default = null

  validation {
    condition     = var.role == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.role.arn))
    error_message = "role.arn must be the ARN of an IAM role. Got \"${try(var.role.arn, "null")}\"."
  }

  validation {
    condition     = var.role == null || (length(var.managed_policy_arns) == 0 && length(var.inline_policies) == 0)
    error_message = "managed_policy_arns and inline_policies are for the role that the module makes. Attach them to your own role yourself."
  }
}

variable "session_manager" {
  description = "Lets people log in with Session Manager, without a key and without an open port: gives the role that the module makes the policy AmazonSSMManagedInstanceCore. Who may log in: account-settings/ssm."
  type        = bool
  default     = true
  nullable    = false
}

variable "managed_policy_arns" {
  description = "More policies for the role that the module makes."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = alltrue([for arn in var.managed_policy_arns : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", arn))])
    error_message = "managed_policy_arns must be ARNs of IAM policies."
  }
}

variable "inline_policies" {
  description = "Own policies for the role that the module makes: name to JSON, such as consumer_policy_json of integration/sqs."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = !contains(keys(var.inline_policies), "schedule")
    error_message = "inline_policies must not use the name schedule."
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

variable "encryption" {
  description = "Encryption of all disks and snapshots: customer_key uses kms_key_arn, aws_key uses the default key of EBS in this account. A change replaces the servers, and stops the plan when a single server has data disks."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. For a group the key must allow the Auto Scaling role, see the README. Create it with security/kms."
  type        = string
  default     = null

  validation {
    condition     = var.kms_key_arn == null ? true : can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-[0-9a-f]{32}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})$", var.kms_key_arn))
    error_message = "kms_key_arn must be the ARN of a KMS key, not an alias. Got \"${coalesce(var.kms_key_arn, "null")}\"."
  }

  validation {
    condition     = (var.encryption == "customer_key") == (var.kms_key_arn != null)
    error_message = "Set kms_key_arn with encryption customer_key, and leave it out with aws_key."
  }
}

variable "root_disk" {
  description = "Disk with the system. size in GiB, null takes the size of the image. type gp3 or io2. iops: 3000 to 80000 for gp3, 100 to 256000 for io2, where it is required. throughput in MiB/s, only for gp3, 125 to 2000, and at most a quarter of iops. It is deleted with the server."
  type = object({
    size       = optional(number, null)
    type       = optional(string, "gp3")
    iops       = optional(number, null)
    throughput = optional(number, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["gp3", "io2"], var.root_disk.type)
    error_message = "root_disk.type must be gp3 or io2. Got \"${var.root_disk.type}\"."
  }

  validation {
    condition     = (contains(keys(local.disk_limits), var.root_disk.type) ? (var.root_disk.size == null ? true : try(floor(var.root_disk.size) == var.root_disk.size && var.root_disk.size >= local.disk_limits[var.root_disk.type].min_size && var.root_disk.size <= local.disk_limits[var.root_disk.type].max_size, false)) && (var.root_disk.iops == null ? var.root_disk.type != "io2" : try(floor(var.root_disk.iops) == var.root_disk.iops && local.disk_limits[var.root_disk.type].max_iops > 0 && var.root_disk.iops >= local.disk_limits[var.root_disk.type].min_iops && var.root_disk.iops <= local.disk_limits[var.root_disk.type].max_iops, false)) && (var.root_disk.size == null || var.root_disk.iops == null ? true : try(var.root_disk.iops <= max(local.disk_limits[var.root_disk.type].min_iops, var.root_disk.size * local.disk_limits[var.root_disk.type].iops_per_gib), false)) && (var.root_disk.throughput == null ? true : try(var.root_disk.type == "gp3" && floor(var.root_disk.throughput) == var.root_disk.throughput && var.root_disk.throughput >= 125 && var.root_disk.throughput <= 2000 && var.root_disk.throughput <= 0.25 * coalesce(var.root_disk.iops, 3000), false)) : true)
    error_message = "root_disk has a size, iops or throughput that its type does not allow. See Disks in the README."
  }
}

variable "data_disks" {
  description = "More disks by label. device_name: such as /dev/sdf. size in GiB, null only with snapshot_id. type gp3, io2, st1 or sc1. snapshot_id: start with the data of a snapshot, counts only when the disk is made. initialization_rate: 100 to 300 MiB/s, loads the snapshot at this speed, costs extra. Disks of a single server stay when it is replaced. Taking one away, or changing its device_name, stops the server, and you start it again by hand. Disks of a group are deleted with each server."
  type = map(object({
    device_name         = string
    size                = optional(number, null)
    type                = optional(string, "gp3")
    iops                = optional(number, null)
    throughput          = optional(number, null)
    snapshot_id         = optional(string, null)
    initialization_rate = optional(number, null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label in keys(var.data_disks) : label if label == "root" || !can(regex("^[a-z][a-z0-9-]{0,30}$", label))]) == 0
    error_message = "data_disks labels start with a lowercase letter, have lowercase letters, digits and -, at most 31, and are not root."
  }

  validation {
    condition     = alltrue([for disk in values(var.data_disks) : contains(["gp3", "io2", "st1", "sc1"], disk.type)])
    error_message = "data_disks type must be gp3, io2, st1 or sc1. Invalid: ${join(", ", [for label, disk in var.data_disks : label if !contains(["gp3", "io2", "st1", "sc1"], disk.type)])}."
  }

  validation {
    condition     = length([for label, disk in var.data_disks : label if !(contains(keys(local.disk_limits), disk.type) ? (disk.size == null ? disk.snapshot_id != null : try(floor(disk.size) == disk.size && disk.size >= local.disk_limits[disk.type].min_size && disk.size <= local.disk_limits[disk.type].max_size, false)) && (disk.iops == null ? disk.type != "io2" : try(floor(disk.iops) == disk.iops && local.disk_limits[disk.type].max_iops > 0 && disk.iops >= local.disk_limits[disk.type].min_iops && disk.iops <= local.disk_limits[disk.type].max_iops, false)) && (disk.size == null || disk.iops == null ? true : try(disk.iops <= max(local.disk_limits[disk.type].min_iops, disk.size * local.disk_limits[disk.type].iops_per_gib), false)) && (disk.throughput == null ? true : try(disk.type == "gp3" && floor(disk.throughput) == disk.throughput && disk.throughput >= 125 && disk.throughput <= 2000 && disk.throughput <= 0.25 * coalesce(disk.iops, 3000), false)) : true)]) == 0
    error_message = "data_disks have a size, iops or throughput that the type does not allow, or neither size nor snapshot_id. Invalid: ${join(", ", [for label, disk in var.data_disks : label if !(contains(keys(local.disk_limits), disk.type) ? (disk.size == null ? disk.snapshot_id != null : try(floor(disk.size) == disk.size && disk.size >= local.disk_limits[disk.type].min_size && disk.size <= local.disk_limits[disk.type].max_size, false)) && (disk.iops == null ? disk.type != "io2" : try(floor(disk.iops) == disk.iops && local.disk_limits[disk.type].max_iops > 0 && disk.iops >= local.disk_limits[disk.type].min_iops && disk.iops <= local.disk_limits[disk.type].max_iops, false)) && (disk.size == null || disk.iops == null ? true : try(disk.iops <= max(local.disk_limits[disk.type].min_iops, disk.size * local.disk_limits[disk.type].iops_per_gib), false)) && (disk.throughput == null ? true : try(disk.type == "gp3" && floor(disk.throughput) == disk.throughput && disk.throughput >= 125 && disk.throughput <= 2000 && disk.throughput <= 0.25 * coalesce(disk.iops, 3000), false)) : true)])}. See Disks in the README."
  }

  validation {
    condition     = alltrue([for disk in values(var.data_disks) : can(regex("^(/dev/(sd|xvd)[b-z]|xvd[b-z][a-z]?)$", disk.device_name))]) && length(distinct([for disk in values(var.data_disks) : disk.device_name])) == length(var.data_disks)
    error_message = "data_disks device_name must be different for each disk, such as /dev/sdf, or xvdf for Windows."
  }

  validation {
    condition     = alltrue([for disk in values(var.data_disks) : disk.snapshot_id == null || can(regex("^snap-[0-9a-f]{8,17}$", disk.snapshot_id))])
    error_message = "data_disks snapshot_id must be a snapshot ID, snap-..."
  }

  validation {
    condition     = length([for label, disk in var.data_disks : label if disk.initialization_rate == null ? false : !try(disk.snapshot_id != null && floor(disk.initialization_rate) == disk.initialization_rate && disk.initialization_rate >= 100 && disk.initialization_rate <= 300, false)]) == 0
    error_message = "data_disks initialization_rate must be a whole number from 100 to 300, and needs snapshot_id."
  }
}

variable "metadata" {
  description = "Metadata service of the servers. Only IMDSv2 with a token is allowed. hop_limit: 1, or 2 when containers on the server need it. tags = true lets the server read its own tags, and then no key in tags may have a space or /. ipv6 = true opens the IPv6 address of the service too, for subnets with only IPv6. Set false to close it again."
  type = object({
    hop_limit = optional(number, 1)
    tags      = optional(bool, false)
    ipv6      = optional(bool, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = try(floor(var.metadata.hop_limit) == var.metadata.hop_limit && var.metadata.hop_limit >= 1 && var.metadata.hop_limit <= 64, false)
    error_message = "metadata.hop_limit must be 1 to 64. Got ${var.metadata.hop_limit}."
  }

  validation {
    condition     = !var.metadata.tags || length([for key in keys(var.tags) : key if !can(regex("^[A-Za-z0-9+=.,_:@-]+$", key)) || contains([".", "..", "_index"], key)]) == 0
    error_message = "metadata.tags = true needs keys in tags that have only letters, digits and + - = . , _ : @, so no space and no /. Invalid keys: ${join(", ", [for key in keys(var.tags) : key if !can(regex("^[A-Za-z0-9+=.,_:@-]+$", key)) || contains([".", "..", "_index"], key)])}."
  }
}

variable "cpu_credits" {
  description = "For t types: standard slows down when the credits are used up, unlimited goes on and may cost extra. Null takes the default of AWS, which is unlimited for all of them but t2."
  type        = string
  default     = null

  validation {
    condition     = var.cpu_credits == null ? true : contains(["standard", "unlimited"], var.cpu_credits) && local.burstable
    error_message = "cpu_credits must be null, standard or unlimited, and works only with t types. Got \"${coalesce(var.cpu_credits, "null")}\" with ${var.instance_type}."
  }
}

variable "detailed_monitoring" {
  description = "Metrics each minute in place of every five minutes. Costs extra for each server. Makes the scaling of a group faster."
  type        = bool
  default     = false
  nullable    = false
}

variable "cpu_options" {
  description = "Changes the processor of the servers. Null takes the default of the type. cores and threads_per_core belong together: fewer cores for software that is paid for each core, or 1 thread for each core for heavy computing. The price of the server stays the same, only the fee for Windows or SQL Server in the image can get lower. nested_virtualization lets the server run virtual machines. sev_snp proves with AMD SEV-SNP on which hardware the server runs. Every type of a group must support it. A change of sev_snp replaces a single server, the others restart it."
  type = object({
    cores                 = optional(number, null)
    threads_per_core      = optional(number, null)
    nested_virtualization = optional(bool, null)
    sev_snp               = optional(bool, null)
  })
  default = null

  validation {
    condition     = var.cpu_options == null ? true : (var.cpu_options.cores == null) == (var.cpu_options.threads_per_core == null) && (var.cpu_options.cores == null ? true : try(floor(var.cpu_options.cores) == var.cpu_options.cores && var.cpu_options.cores >= 1 && contains([1, 2], var.cpu_options.threads_per_core), false))
    error_message = "cpu_options needs cores and threads_per_core together: cores as a whole number from 1, and 1 or 2 threads."
  }

  validation {
    condition     = var.cpu_options == null ? true : !(coalesce(var.cpu_options.sev_snp, false) && (coalesce(var.cpu_options.nested_virtualization, false) || var.nitro_enclaves))
    error_message = "cpu_options.sev_snp needs an AMD type, so it does not work with nested_virtualization, which needs Intel. AWS does not allow it with nitro_enclaves either."
  }
}

variable "nitro_enclaves" {
  description = "Lets the server start Nitro Enclaves: closed areas without network or login, for work with keys and personal data. A change replaces a single server."
  type        = bool
  default     = false
  nullable    = false
}

variable "ipv6" {
  description = "IPv6 for the first network card, in a subnet that has IPv6. Null leaves it to the subnet. addresses: how many AWS gives to each server, null for what the subnet gives. primary = true makes the first one permanent, which an IPv6 target group needs. It cannot be turned off for a server that has it."
  type = object({
    addresses = optional(number, null)
    primary   = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.ipv6 == null ? true : var.ipv6.addresses == null ? var.ipv6.primary : try(floor(var.ipv6.addresses) == var.ipv6.addresses && var.ipv6.addresses >= 1, false)
    error_message = "ipv6 needs addresses as a whole number from 1, primary = true, or both."
  }
}

variable "connection_tracking" {
  description = "How many seconds a security group remembers a quiet connection of the first network card, for servers with very many connections. tcp_established: 60 to 432000, AWS takes 432000, or 350 on types of Nitro v6. udp_stream: 60 to 180. udp: 30 to 60. Null keeps what AWS has, also when you take a value away."
  type = object({
    tcp_established = optional(number, null)
    udp_stream      = optional(number, null)
    udp             = optional(number, null)
  })
  default = null

  validation {
    condition     = var.connection_tracking == null ? true : length([for value in values(var.connection_tracking) : value if value != null]) > 0 && try(floor(coalesce(var.connection_tracking.tcp_established, 60)) == coalesce(var.connection_tracking.tcp_established, 60) && coalesce(var.connection_tracking.tcp_established, 60) >= 60 && coalesce(var.connection_tracking.tcp_established, 60) <= 432000, false)
    error_message = "connection_tracking needs at least one value, and tcp_established must be a whole number from 60 to 432000."
  }

  validation {
    condition     = var.connection_tracking == null ? true : try(floor(coalesce(var.connection_tracking.udp_stream, 60)) == coalesce(var.connection_tracking.udp_stream, 60) && coalesce(var.connection_tracking.udp_stream, 60) >= 60 && coalesce(var.connection_tracking.udp_stream, 60) <= 180 && floor(coalesce(var.connection_tracking.udp, 30)) == coalesce(var.connection_tracking.udp, 30) && coalesce(var.connection_tracking.udp, 30) >= 30 && coalesce(var.connection_tracking.udp, 30) <= 60, false)
    error_message = "connection_tracking.udp_stream must be a whole number from 60 to 180, and udp from 30 to 60."
  }
}

variable "placement" {
  description = "Where the servers stand. strategy makes a placement group: cluster (close together, one zone), spread (each on other hardware) or partition with partitions from 1 to 7. group_name uses yours. tenancy = dedicated is hardware only for your account and costs extra, not with spread, and with at most 2 partitions. partition_number puts a single server into this partition, of strategy partition or of the group in group_name. A group spreads its servers over the partitions by itself."
  type = object({
    strategy         = optional(string, null)
    partitions       = optional(number, null)
    group_name       = optional(string, null)
    partition_number = optional(number, null)
    tenancy          = optional(string, "default")
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.placement.strategy == null ? true : contains(["cluster", "spread", "partition"], var.placement.strategy) && var.placement.group_name == null
    error_message = "placement.strategy must be cluster, spread or partition, and cannot be used with group_name."
  }

  validation {
    condition     = var.placement.partitions == null ? true : var.placement.strategy == "partition" && var.placement.partitions >= 1 && var.placement.partitions <= 7
    error_message = "placement.partitions must be 1 to 7, and needs strategy partition."
  }

  validation {
    condition     = var.placement.partition_number == null ? true : var.single != null && (var.placement.group_name != null || var.placement.strategy == "partition") && try(floor(var.placement.partition_number) == var.placement.partition_number && var.placement.partition_number >= 1 && var.placement.partition_number <= (var.placement.strategy == "partition" ? coalesce(var.placement.partitions, 2) : 7), false)
    error_message = "placement.partition_number is for single, with strategy partition or with group_name. It must be 1 to 7, and not above partitions, which is 2 when left out."
  }

  validation {
    condition     = contains(["default", "dedicated"], var.placement.tenancy)
    error_message = "placement.tenancy must be default or dedicated. Got \"${var.placement.tenancy}\"."
  }

  validation {
    condition     = var.placement.tenancy != "dedicated" || var.placement.strategy != "spread" && coalesce(var.placement.partitions, 1) <= 2
    error_message = "placement.tenancy dedicated does not work with strategy spread, and allows at most 2 partitions."
  }

  validation {
    condition     = var.placement.strategy != "cluster" || try(var.group.one_zone, true)
    error_message = "placement.strategy cluster works in one zone only. Set group.one_zone = true."
  }
}

variable "capacity_reservation" {
  description = "Reserved room for the servers. create makes a reservation: one server for single, servers_per_subnet in each subnet of a group. You pay for it from the start, also when no server uses it. With placement.strategy cluster it is inside that group, and spread and partition allow none. ids or resource_group_arn use yours. only = true starts no server outside of it, for group. A single server always uses only the reservation."
  type = object({
    create             = optional(bool, false)
    servers_per_subnet = optional(number, 1)
    ids                = optional(list(string), [])
    resource_group_arn = optional(string, null)
    only               = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.capacity_reservation == null ? true : length([for set in [var.capacity_reservation.create, length(var.capacity_reservation.ids) > 0, var.capacity_reservation.resource_group_arn != null] : set if set]) == 1
    error_message = "capacity_reservation needs exactly one of create = true, ids and resource_group_arn."
  }

  validation {
    condition     = var.capacity_reservation == null ? true : !var.capacity_reservation.create || !contains(["spread", "partition"], coalesce(var.placement.strategy, "none"))
    error_message = "capacity_reservation.create does not work with placement.strategy ${coalesce(var.placement.strategy, "null")}, because AWS reserves no room in such a group. Use strategy cluster or none."
  }

  validation {
    condition     = var.capacity_reservation == null ? true : alltrue([for id in var.capacity_reservation.ids : can(regex("^cr-[0-9a-f]{8,17}$", id))]) && (var.group != null || length(var.capacity_reservation.ids) <= 1)
    error_message = "capacity_reservation.ids must be cr-..., and only one for a single server."
  }

  validation {
    condition     = var.capacity_reservation == null ? true : try(floor(var.capacity_reservation.servers_per_subnet) == var.capacity_reservation.servers_per_subnet && var.capacity_reservation.servers_per_subnet >= 1, false) && (var.group != null || (var.capacity_reservation.servers_per_subnet == 1 && !var.capacity_reservation.only))
    error_message = "capacity_reservation.servers_per_subnet must be 1 or more. servers_per_subnet and only are for group."
  }
}

variable "scaling" {
  description = "How a group changes its number of servers. cpu: average CPU in percent to hold, 0 is off. requests: requests each minute for one server, with load_balancer_arn and the label in target_group_arns. queue: messages of an SQS queue for one server. metrics by label: any other CloudWatch metric that falls when there are more servers, held at target. dimensions null means this group, period is 10, 30 or 60 seconds. scale_in = false lets all of these only add servers. forecast learns the daily pattern of the CPU: off, watch (only shows it) or on. forecast_lead_seconds: how long before the need the servers start, null is 300. schedules by label: cron with 5 fields, timezone, and min_size, max_size or desired_size."
  type = object({
    cpu = optional(number, 60)
    requests = optional(object({
      per_server        = number
      load_balancer_arn = string
      target_group      = string
    }), null)
    queue = optional(object({
      name                = string
      messages_per_server = number
    }), null)
    metrics = optional(map(object({
      target     = number
      namespace  = string
      name       = string
      statistic  = optional(string, "Average")
      dimensions = optional(map(string), null)
      unit       = optional(string, null)
      period     = optional(number, null)
    })), {})
    scale_in              = optional(bool, true)
    forecast              = optional(string, "off")
    forecast_lead_seconds = optional(number, null)
    schedules = optional(map(object({
      cron         = string
      timezone     = optional(string, "UTC")
      min_size     = optional(number, null)
      max_size     = optional(number, null)
      desired_size = optional(number, null)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.group != null || jsonencode(var.scaling) == jsonencode({ cpu = 60, forecast = "off", forecast_lead_seconds = null, metrics = {}, queue = null, requests = null, scale_in = true, schedules = {} })
    error_message = "scaling works only with group."
  }

  validation {
    condition     = var.scaling.cpu >= 0 && var.scaling.cpu <= 100
    error_message = "scaling.cpu must be 1 to 100, or 0 for off. Got ${var.scaling.cpu}."
  }

  validation {
    condition     = var.scaling.requests == null ? true : var.scaling.requests.per_server > 0 && contains(keys(var.target_group_arns), var.scaling.requests.target_group) && can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:loadbalancer/app/[A-Za-z0-9-]+/[0-9a-f]+$", var.scaling.requests.load_balancer_arn))
    error_message = "scaling.requests needs per_server above 0, the ARN of an application load balancer, and a target_group that is a label of target_group_arns."
  }

  validation {
    condition     = var.scaling.queue == null ? true : var.scaling.queue.messages_per_server > 0 && can(regex("^[A-Za-z0-9_-]{1,80}(\\.fifo)?$", var.scaling.queue.name))
    error_message = "scaling.queue needs the name of an SQS queue, not its ARN or URL, and messages_per_server above 0."
  }

  validation {
    condition     = contains(["off", "watch", "on"], var.scaling.forecast) && (var.scaling.forecast == "off" || var.scaling.cpu > 0)
    error_message = "scaling.forecast must be off, watch or on, and needs scaling.cpu above 0. Got \"${var.scaling.forecast}\"."
  }

  validation {
    condition     = var.scaling.forecast_lead_seconds == null ? true : var.scaling.forecast != "off" && try(floor(var.scaling.forecast_lead_seconds) == var.scaling.forecast_lead_seconds && var.scaling.forecast_lead_seconds >= 0 && var.scaling.forecast_lead_seconds < 3600, false)
    error_message = "scaling.forecast_lead_seconds must be a whole number from 0 to 3599, and needs forecast watch or on."
  }

  validation {
    condition     = length([for label, metric in var.scaling.metrics : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && metric.target > 0 && length(metric.namespace) > 0 && length(metric.name) > 0 && contains(["Average", "Maximum", "Minimum", "SampleCount", "Sum"], metric.statistic) && (metric.period == null ? true : contains([10, 30, 60], metric.period)))]) == 0
    error_message = "scaling.metrics needs labels of lowercase letters, digits and -, a target above 0, a namespace and a name, statistic Average, Maximum, Minimum, SampleCount or Sum, and period 10, 30 or 60. Invalid: ${join(", ", [for label, metric in var.scaling.metrics : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && metric.target > 0 && length(metric.namespace) > 0 && length(metric.name) > 0 && contains(["Average", "Maximum", "Minimum", "SampleCount", "Sum"], metric.statistic) && (metric.period == null ? true : contains([10, 30, 60], metric.period)))])}."
  }

  validation {
    condition     = length([for label, schedule in var.scaling.schedules : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && can(regex("^\\S+( \\S+){4}$", schedule.cron)) && length([for size in [schedule.min_size, schedule.max_size, schedule.desired_size] : size if size != null]) > 0)]) == 0
    error_message = "scaling.schedules needs labels of lowercase letters, digits and -, a cron with 5 fields such as 0 7 * * 1-5, and at least one size. Invalid: ${join(", ", [for label, schedule in var.scaling.schedules : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && can(regex("^\\S+( \\S+){4}$", schedule.cron)) && length([for size in [schedule.min_size, schedule.max_size, schedule.desired_size] : size if size != null]) > 0)])}."
  }
}

variable "spot" {
  description = "Cheaper servers that AWS can take back after a warning of 2 minutes, for a group. percent of the servers that are Spot, above on_demand_base servers that never are. max_price for each hour, null is the On-Demand price. Name other_instance_types too, so that AWS finds more room."
  type = object({
    percent        = number
    on_demand_base = optional(number, 0)
    max_price      = optional(string, null)
  })
  default = null

  validation {
    condition     = var.spot == null || var.group != null
    error_message = "spot works only with group."
  }

  validation {
    condition     = var.spot == null ? true : try(floor(var.spot.percent) == var.spot.percent && var.spot.percent >= 1 && var.spot.percent <= 100 && floor(var.spot.on_demand_base) == var.spot.on_demand_base && var.spot.on_demand_base >= 0, false)
    error_message = "spot.percent must be a whole number from 1 to 100, and on_demand_base 0 or more."
  }

  validation {
    condition     = try(var.spot.max_price, null) == null ? true : can(regex("^[0-9]+(\\.[0-9]+)?$", var.spot.max_price))
    error_message = "spot.max_price must be a price in USD such as 0.05."
  }
}

variable "rolling_update" {
  description = "Replaces the servers of a group step by step after each change of the template. min_healthy and max_healthy in percent of the group: 100 and 110 starts a new server before an old one goes, also when AWS replaces a broken one. auto_rollback goes back to the last template when it fails, or when one of alarm_names fires, such as alarms of your load balancer. checkpoints: stop at these percentages, the last is 100, and wait. protected_servers: Ignore, Refresh or Wait for servers with scale-in protection. standby_servers: Ignore, Terminate or Wait for servers that you put into standby. enabled = false changes only new servers."
  type = object({
    enabled       = optional(bool, true)
    min_healthy   = optional(number, 100)
    max_healthy   = optional(number, 110)
    auto_rollback = optional(bool, true)
    alarm_names   = optional(list(string), [])
    checkpoints = optional(object({
      percentages  = list(number)
      wait_seconds = optional(number, 3600)
    }), null)
    protected_servers = optional(string, "Ignore")
    standby_servers   = optional(string, "Ignore")
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.group != null || jsonencode(var.rolling_update) == jsonencode({ alarm_names = [], auto_rollback = true, checkpoints = null, enabled = true, max_healthy = 110, min_healthy = 100, protected_servers = "Ignore", standby_servers = "Ignore" })
    error_message = "rolling_update works only with group."
  }

  validation {
    condition     = var.rolling_update.min_healthy >= 0 && var.rolling_update.min_healthy <= 100 && var.rolling_update.max_healthy >= 100 && var.rolling_update.max_healthy <= 200 && var.rolling_update.max_healthy - var.rolling_update.min_healthy <= 100 && !(var.rolling_update.min_healthy == 100 && var.rolling_update.max_healthy == 100)
    error_message = "rolling_update.min_healthy must be 0 to 100 and max_healthy 100 to 200, at most 100 apart and not both 100. Got ${var.rolling_update.min_healthy} and ${var.rolling_update.max_healthy}."
  }

  validation {
    condition     = var.rolling_update.checkpoints == null ? true : try(jsonencode(var.rolling_update.checkpoints.percentages) == jsonencode([for text in sort([for value in distinct(var.rolling_update.checkpoints.percentages) : format("%03d", value)]) : tonumber(text)]) && element(var.rolling_update.checkpoints.percentages, -1) == 100 && var.rolling_update.checkpoints.percentages[0] >= 1 && var.rolling_update.checkpoints.wait_seconds >= 0 && var.rolling_update.checkpoints.wait_seconds <= 172800, false)
    error_message = "rolling_update.checkpoints needs rising percentages that end with 100, such as [20, 100], and wait_seconds of 0 to 172800."
  }

  validation {
    condition     = contains(["Ignore", "Refresh", "Wait"], var.rolling_update.protected_servers)
    error_message = "rolling_update.protected_servers must be Ignore, Refresh or Wait. Got \"${var.rolling_update.protected_servers}\"."
  }

  validation {
    condition     = contains(["Ignore", "Terminate", "Wait"], var.rolling_update.standby_servers)
    error_message = "rolling_update.standby_servers must be Ignore, Terminate or Wait. Got \"${var.rolling_update.standby_servers}\"."
  }
}

variable "lifecycle_hooks" {
  description = "Pauses for the servers of a group, by label. on: launch (before it gets traffic) or terminate (before it is deleted). wait_seconds, 30 to 7200: how long to wait for the answer CompleteLifecycleAction. if_no_answer: CONTINUE, or ABANDON, which deletes a new server. EventBridge gets an event for each pause. notify sends it to an SNS topic or SQS queue too, with a role that may do that."
  type = map(object({
    on           = string
    wait_seconds = number
    if_no_answer = string
    metadata     = optional(string, null)
    notify = optional(object({
      target_arn = string
      role_arn   = string
    }), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length(var.lifecycle_hooks) == 0 || var.group != null
    error_message = "lifecycle_hooks work only with group."
  }

  validation {
    condition     = try(var.group.on_abandoned_hook, null) != "retain" || anytrue([for hook in values(var.lifecycle_hooks) : hook.on == "terminate"])
    error_message = "group.on_abandoned_hook = retain needs an entry of lifecycle_hooks with on = terminate."
  }

  validation {
    condition     = length([for label, hook in var.lifecycle_hooks : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && contains(["launch", "terminate"], hook.on) && hook.wait_seconds >= 30 && hook.wait_seconds <= 7200 && contains(["CONTINUE", "ABANDON"], hook.if_no_answer))]) == 0
    error_message = "lifecycle_hooks needs labels of lowercase letters, digits and -, on launch or terminate, wait_seconds of 30 to 7200, and if_no_answer CONTINUE or ABANDON. Invalid: ${join(", ", [for label, hook in var.lifecycle_hooks : label if !(can(regex("^[a-z][a-z0-9-]{0,62}$", label)) && contains(["launch", "terminate"], hook.on) && hook.wait_seconds >= 30 && hook.wait_seconds <= 7200 && contains(["CONTINUE", "ABANDON"], hook.if_no_answer))])}."
  }

  validation {
    condition     = length([for label, hook in var.lifecycle_hooks : label if !(hook.notify == null ? true : can(regex("^arn:aws[a-z-]*:(sns|sqs):[a-z0-9-]+:[0-9]{12}:.+$", hook.notify.target_arn)) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", hook.notify.role_arn)))]) == 0
    error_message = "lifecycle_hooks notify needs target_arn of an SNS topic or SQS queue, and role_arn."
  }
}

variable "warm_pool" {
  description = "Servers of a group that are already prepared and start faster. state: Stopped (you pay for the disks) or Running (you pay for the servers). min_size: how many at least. max_prepared: running and prepared together, null is max_size of the group. reuse puts servers back when the group shrinks. Not with spot."
  type = object({
    state        = optional(string, "Stopped")
    min_size     = optional(number, 0)
    max_prepared = optional(number, null)
    reuse        = optional(bool, false)
  })
  default = null

  validation {
    condition     = var.warm_pool == null || (var.group != null && var.spot == null)
    error_message = "warm_pool works only with group, and not with spot."
  }

  validation {
    condition     = var.warm_pool == null ? true : contains(["Stopped", "Running"], var.warm_pool.state) && var.warm_pool.min_size >= 0
    error_message = "warm_pool.state must be Stopped or Running, and min_size 0 or more."
  }
}

variable "backup" {
  description = "Adds a single server with all its disks to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up EC2. Null adds nothing. Create the plan with storage/backup."
  type = object({
    plan_id  = string
    role_arn = string
  })
  default = null

  validation {
    condition     = var.backup == null || var.single != null
    error_message = "backup works only with single, because the servers of a group are temporary. Keep their data in a database, EFS or S3."
  }

  validation {
    condition     = var.backup == null ? true : try(length(var.backup.plan_id) > 0, false) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.backup.role_arn))
    error_message = "backup needs plan_id, and role_arn of an IAM role."
  }
}

variable "maintenance_times" {
  description = "Hours of the week, by label, in which AWS may stop, reboot or end the servers for planned maintenance. Empty (default) lets AWS choose. days: sunday to saturday, on which a block begins. start_hour: 0 to 23 in UTC. hours: its length, 2 to 24. All blocks together need at least 4 hours a week."
  type = map(object({
    days       = set(string)
    start_hour = number
    hours      = number
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label, time in var.maintenance_times : label if !try(length(time.days) > 0 && length(setsubtract(time.days, local.week_days)) == 0, false)]) == 0
    error_message = "maintenance_times[*].days needs at least one of ${join(", ", local.week_days)}, in lowercase. Wrong for: ${join(", ", [for label, time in var.maintenance_times : label if !try(length(time.days) > 0 && length(setsubtract(time.days, local.week_days)) == 0, false)])}."
  }

  validation {
    condition     = length([for label, time in var.maintenance_times : label if !try(contains(range(24), time.start_hour) && contains(range(2, 25), time.hours), false)]) == 0
    error_message = "maintenance_times[*] needs a start_hour of 0 to 23 and hours of 2 to 24, both whole numbers. Wrong for: ${join(", ", [for label, time in var.maintenance_times : label if !try(contains(range(24), time.start_hour) && contains(range(2, 25), time.hours), false)])}."
  }

  validation {
    condition     = length(var.maintenance_times) == 0 || try(sum([for time in values(var.maintenance_times) : length(time.days) * time.hours]) >= 4, true)
    error_message = "maintenance_times has ${try(sum([for time in values(var.maintenance_times) : length(time.days) * time.hours]), 0)} hours a week. AWS needs at least 4."
  }

  validation {
    condition = try(one([
      for hours in [flatten([for time in values(var.maintenance_times) : [for day in time.days : [for hour in range(time.hours) : (index(local.week_days, day) * 24 + time.start_hour + hour) % 168]]])] : length(distinct(hours)) == length(hours)
    ]), true)
    error_message = "maintenance_times names some hours twice. The blocks must not overlap, also not over midnight."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: cpu (90 percent), status_check, disk_check, surplus_credits (t types that are not standard), and for a group servers_low (below min_size) and max_size_reached. disabled skips single keys, thresholds changes them."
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
    condition     = length(setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys)) == 0
    error_message = "alarms.disabled and alarms.thresholds have unknown keys: ${join(", ", setsubtract(setunion(var.alarms.disabled, keys(var.alarms.thresholds)), local.alarm_keys))}. Allowed: ${join(", ", local.alarm_keys)}."
  }

  validation {
    condition     = length([for key, value in var.alarms.thresholds : key if try(value <= 0, true)]) == 0
    error_message = "alarms.thresholds must be above 0. Invalid keys: ${join(", ", [for key, value in var.alarms.thresholds : key if try(value <= 0, true)])}."
  }
}

variable "alerts" {
  description = "Messages about events, by label, to an SNS topic that allows events.amazonaws.com. events of a single server: running, stopped, terminated. events of a group: launched, launch_failed, terminated, terminate_failed, update_started, update_succeeded, update_failed, update_rolled_back. Null takes stopped and terminated, or all that failed and update_rolled_back. enabled = false pauses it."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), null)
    enabled       = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = length([for label in keys(var.alerts) : label if !can(regex("^[a-z][a-z0-9-]{0,17}$", label))]) == 0
    error_message = "alerts labels start with a lowercase letter and have at most 18 lowercase letters, digits and -."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}$", alert.sns_topic_arn))])
    error_message = "alerts sns_topic_arn must be the ARN of a standard SNS topic. EventBridge cannot send to a FIFO topic."
  }

  validation {
    condition     = alltrue([for alert in values(var.alerts) : alert.events == null ? true : length(alert.events) > 0 && length(setsubtract(alert.events, keys(local.event_names))) == 0])
    error_message = "alerts events must be at least one of ${join(", ", keys(local.event_names))}."
  }
}
