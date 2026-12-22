variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name>, which is the node group name, and the Application tag. Letters, digits, - and _ only."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]*$", var.application))
    error_message = "application must start with a letter or digit and contain only letters, digits, - and _. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of dev, staging or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which is the node group name (1 to 63 characters). Letters, digits, - and _ only. Changing it replaces the node group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits, - and _. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 63
    error_message = "The rendered node group name <application>-<environment>-<name> is ${length("${var.application}-${var.environment}-${var.name}")} characters. Allowed: at most 63 characters (EKS node group name limit)."
  }
}

variable "tags" {
  description = "Additional tags for the node group, launch template, node role, instances, volumes and alarms. At most 46 entries. Governance tags (Application, Environment, Name, ManagedBy) are merged last and win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS allows 50 per resource and the module adds 4 governance tags). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case. Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "kms_key_arn" {
  description = "ARN of the customer managed KMS key that encrypts every EBS volume in the launch template (the root volume). Required. ARN form only. The key must be symmetric (SYMMETRIC_DEFAULT, ENCRYPT_DECRYPT), enabled, customer managed, in the cluster's account, Region and partition. The key policy must allow the Auto Scaling service-linked role (see the README). Create the key with security/kms at the root of your stack and pass its arn. Changing it replaces the launch template and the node group."
  type        = string
  nullable    = false

  validation {
    condition     = length(var.kms_key_arn) <= 256 && can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/([0-9a-f-]{36}|mrk-[0-9a-f]{32})$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN (arn:<partition>:kms:<region>:<account>:key/<key-id>). Key IDs, aliases and AWS managed keys are not accepted. Got \"${var.kms_key_arn}\"."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the node role. null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn must be null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>). Got \"${coalesce(var.permissions_boundary_arn, "null")}\"."
  }
}

variable "cluster_name" {
  description = "Name of the EKS cluster this node group joins. Pass the cluster module's name output. Changing it replaces the node group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,99}$", var.cluster_name))
    error_message = "cluster_name must be an EKS cluster name (1 to 100 characters, letters, digits, - and _, starting with a letter or digit). Got \"${var.cluster_name}\"."
  }
}

variable "kubernetes_version" {
  description = "Kubernetes version of the node group, for example \"1.33\". null follows the cluster's version. Changing it upgrades the nodes (rolling, per update). Must not be ahead of the control plane."
  type        = string
  default     = null

  validation {
    condition     = var.kubernetes_version == null ? true : can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "kubernetes_version must be null or a minor version such as \"1.33\". Got \"${coalesce(var.kubernetes_version, "null")}\"."
  }
}

variable "network" {
  description = "Subnets the nodes launch into. subnet_ids needs at least two subnets in different Availability Zones when ha.multi_az is true. Every subnet must be in the cluster's VPC and have free IP addresses for the nodes."
  type = object({
    subnet_ids = list(string)
  })
  nullable = false

  validation {
    condition     = length(var.network.subnet_ids) >= 1 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids)
    error_message = "network.subnet_ids must list at least one subnet, with no duplicates. Got ${length(var.network.subnet_ids)} entries."
  }

  validation {
    condition     = alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "network.subnet_ids must be subnet IDs (subnet-<hex>). Invalid: ${join(", ", [for id in var.network.subnet_ids : id if !can(regex("^subnet-[0-9a-f]{8,17}$", id))])}."
  }
}

variable "compute" {
  description = <<-EOT
    Node instance settings.
    ami_type: EKS AMI type. AL2 types are rejected (AWS stopped publishing AL2 AMIs on 2025-11-26). Default AL2023_x86_64_STANDARD.
    capacity_type: ON_DEMAND or SPOT. CAPACITY_BLOCK is not accepted by this module.
    instance_types: at most 20 instance types. Default t3.medium.
    labels: Kubernetes node labels, at most 50.
    taints: at most 50 taints, effect NO_SCHEDULE, NO_EXECUTE or PREFER_NO_SCHEDULE.
    user_data: optional plain-text user data (the module base64-encodes it). Never put a secret here; it is stored in the launch template and visible to anyone who can read it.
  EOT
  type = object({
    ami_type       = optional(string, "AL2023_x86_64_STANDARD")
    capacity_type  = optional(string, "ON_DEMAND")
    instance_types = optional(list(string), ["t3.medium"])
    labels         = optional(map(string), {})
    taints = optional(list(object({
      key    = string
      value  = optional(string)
      effect = string
    })), [])
    user_data = optional(string)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["AL2023_x86_64_STANDARD", "AL2023_ARM_64_STANDARD", "BOTTLEROCKET_x86_64", "BOTTLEROCKET_ARM_64", "WINDOWS_CORE_2019_x86_64", "WINDOWS_FULL_2019_x86_64", "WINDOWS_CORE_2022_x86_64", "WINDOWS_FULL_2022_x86_64", "WINDOWS_CORE_2025_x86_64", "WINDOWS_FULL_2025_x86_64"], var.compute.ami_type)
    error_message = "compute.ami_type must be one of the AL2023, Bottlerocket or Windows AMI types. AL2 types are rejected (AWS no longer publishes AL2 AMIs). Got \"${var.compute.ami_type}\"."
  }

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.compute.capacity_type)
    error_message = "compute.capacity_type must be ON_DEMAND or SPOT. Got \"${var.compute.capacity_type}\"."
  }

  validation {
    condition     = length(var.compute.instance_types) >= 1 && length(var.compute.instance_types) <= 20
    error_message = "compute.instance_types must hold 1 to 20 instance types. Got ${length(var.compute.instance_types)}."
  }

  validation {
    condition     = length(var.compute.labels) <= 50
    error_message = "compute.labels allows at most 50 labels. Got ${length(var.compute.labels)}."
  }

  validation {
    condition     = length(var.compute.taints) <= 50 && alltrue([for taint in var.compute.taints : contains(["NO_SCHEDULE", "NO_EXECUTE", "PREFER_NO_SCHEDULE"], taint.effect)])
    error_message = "compute.taints allows at most 50 taints, each with effect NO_SCHEDULE, NO_EXECUTE or PREFER_NO_SCHEDULE. Bad effects: ${join(", ", [for taint in var.compute.taints : taint.effect if !contains(["NO_SCHEDULE", "NO_EXECUTE", "PREFER_NO_SCHEDULE"], taint.effect)])}."
  }

  validation {
    condition     = var.compute.user_data == null ? true : length(var.compute.user_data) <= 16384
    error_message = "compute.user_data must be at most 16,384 characters (launch template limit before base64 encoding)."
  }
}

variable "scaling" {
  description = "Node count. min_size, max_size and desired_size: 0 <= min_size <= desired_size <= max_size and max_size >= 1. desired_size null starts at min_size; after creation the autoscaler owns desired size (the module ignores changes to it). Raising min_size above the stored desired size can be rejected by EKS."
  type = object({
    min_size     = optional(number, 2)
    max_size     = optional(number, 4)
    desired_size = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.scaling.min_size >= 0 && var.scaling.max_size >= 1 && var.scaling.max_size >= var.scaling.min_size && var.scaling.max_size <= 100
    error_message = "scaling needs 0 <= min_size <= max_size, max_size >= 1 and max_size <= 100. Got min_size ${var.scaling.min_size}, max_size ${var.scaling.max_size}."
  }

  validation {
    condition     = var.scaling.desired_size == null ? true : var.scaling.desired_size >= var.scaling.min_size && var.scaling.desired_size <= var.scaling.max_size
    error_message = "scaling.desired_size must be between min_size (${var.scaling.min_size}) and max_size (${var.scaling.max_size}). Got ${coalesce(var.scaling.desired_size, -1)}."
  }
}

variable "update" {
  description = "Rolling update limits for node replacement. Set max_unavailable or max_unavailable_percentage, not both (set max_unavailable to null when using the percentage). Default: one node at a time."
  type = object({
    max_unavailable            = optional(number, 1)
    max_unavailable_percentage = optional(number)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !(var.update.max_unavailable != null && var.update.max_unavailable_percentage != null)
    error_message = "update: set max_unavailable or max_unavailable_percentage, not both. Set max_unavailable to null when you use the percentage."
  }

  validation {
    condition     = var.update.max_unavailable_percentage == null ? true : var.update.max_unavailable_percentage >= 1 && var.update.max_unavailable_percentage <= 100
    error_message = "update.max_unavailable_percentage must be between 1 and 100. Got ${coalesce(var.update.max_unavailable_percentage, -1)}."
  }
}

variable "storage" {
  description = "Root EBS volume of every node. Always encrypted with kms_key_arn. root_device_name is the AMI root device: /dev/xvda for AL2023 and Bottlerocket OS, /dev/sda1 for Windows (unverified for every AMI, see the README)."
  type = object({
    root_device_name = optional(string, "/dev/xvda")
    root_volume_size = optional(number, 50)
    root_volume_type = optional(string, "gp3")
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["/dev/xvda", "/dev/sda1"], var.storage.root_device_name)
    error_message = "storage.root_device_name must be /dev/xvda or /dev/sda1. Got \"${var.storage.root_device_name}\"."
  }

  validation {
    condition     = var.storage.root_volume_size >= 1 && var.storage.root_volume_size <= 16384
    error_message = "storage.root_volume_size must be 1 to 16,384 GiB. Got ${var.storage.root_volume_size}."
  }

  validation {
    condition     = contains(["gp2", "gp3", "io1", "io2"], var.storage.root_volume_type)
    error_message = "storage.root_volume_type must be gp2, gp3, io1 or io2. Got \"${var.storage.root_volume_type}\"."
  }
}

variable "metadata" {
  description = "Instance metadata options. IMDSv2 is required on every node (not configurable). hop_limit is the PUT response hop limit: 1 blocks containers from reaching IMDS; use 2 when pods use IMDS with IMDSv2."
  type = object({
    hop_limit = optional(number, 1)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.metadata.hop_limit >= 1 && var.metadata.hop_limit <= 64
    error_message = "metadata.hop_limit must be between 1 and 64. Got ${var.metadata.hop_limit}."
  }
}

variable "repair" {
  description = "Managed node repair. Enabled by default. Not supported with Windows AMIs: setting enabled = true with a WINDOWS_* compute.ami_type is rejected."
  type = object({
    enabled = optional(bool, true)
  })
  default  = {}
  nullable = false

  validation {
    condition     = !var.repair.enabled || !startswith(var.compute.ami_type, "WINDOWS_")
    error_message = "repair.enabled must be false with a Windows AMI (compute.ami_type = \"${var.compute.ami_type}\"). Node repair does not support Windows nodes."
  }
}

variable "node_role" {
  description = "Node IAM role options. cni_policy attaches AmazonEKS_CNI_Policy to the node role (on by default, because the VPC CNI on nodes needs it until a Pod Identity role is supported)."
  type = object({
    cni_policy = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "ha" {
  description = "High availability. multi_az needs at least two Availability Zones among network.subnet_ids and a minimum size of at least 2."
  type = object({
    multi_az = optional(bool, true)
  })
  default  = {}
  nullable = false
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. thresholds overrides a default threshold by key. Keys: in_service_below_min, at_max_size, capacity_shortfall. sns_topic_arn is the alarm and OK action."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["in_service_below_min", "at_max_size", "capacity_shortfall"], key)])
    error_message = "alarms.disabled has unknown keys: ${join(", ", [for key in var.alarms.disabled : key if !contains(["in_service_below_min", "at_max_size", "capacity_shortfall"], key)])}. Allowed: in_service_below_min, at_max_size, capacity_shortfall."
  }

  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["in_service_below_min", "at_max_size", "capacity_shortfall"], key)])
    error_message = "alarms.thresholds has unknown keys: ${join(", ", [for key in keys(var.alarms.thresholds) : key if !contains(["in_service_below_min", "at_max_size", "capacity_shortfall"], key)])}. Allowed: in_service_below_min, at_max_size, capacity_shortfall."
  }

  validation {
    condition     = var.alarms.sns_topic_arn == null ? true : can(regex("^arn:aws[a-z-]*:sns:[a-z0-9-]+:[0-9]{12}:[A-Za-z0-9_-]{1,256}(\\.fifo)?$", var.alarms.sns_topic_arn))
    error_message = "alarms.sns_topic_arn must be null or an SNS topic ARN. Got \"${coalesce(var.alarms.sns_topic_arn, "null")}\"."
  }
}
