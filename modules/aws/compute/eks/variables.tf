variable "application" {
  description = "First part of every name <application>-<environment>-<name>. Letters, digits, _ and -. It cannot change later."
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
  description = "Last part of every name <application>-<environment>-<name>. Letters, digits, _ and -. It cannot change later."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name must be non-empty and have only letters, digits, _ and -. Got \"${var.name}\"."
  }

  validation {
    condition     = length("${var.application}-${var.environment}-${var.name}") <= 90
    error_message = "<application>-<environment>-<name> must be at most 90 characters. Got ${length("${var.application}-${var.environment}-${var.name}")}."
  }
}

variable "tags" {
  description = "Additional tags, also for the nodes and their disks. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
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

variable "kubernetes_version" {
  description = "Kubernetes version, such as 1.36. Raise it by one at a time: the control plane goes first, then the add-ons and the nodes. AWS raises it by itself at the end of its support, and then the plan stops until you raise it here too."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "kubernetes_version must be a version such as 1.36. Got \"${var.kubernetes_version}\"."
  }
}

variable "extended_support" {
  description = "Stay on a version for 12 more months after its standard support ends. The cluster then costs 6 times as much per hour. With false AWS raises the version by itself."
  type        = bool
  default     = false
  nullable    = false
}

variable "subnet_ids" {
  description = "Private subnets in at least two zones, for the control plane, and for nodes and Fargate that name no own ones. From network/vpc."
  type        = list(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) >= 2 && alltrue([for id in var.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))])
    error_message = "subnet_ids needs at least two subnet IDs, subnet-..."
  }
}

variable "security_group_ids" {
  description = "More security groups for the network cards of the control plane, up to 4. AWS always adds the security group of the cluster, which nodes and pods use too."
  type        = list(string)
  default     = []
  nullable    = false

  validation {
    condition     = length(var.security_group_ids) <= 4 && alltrue([for id in var.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "security_group_ids takes up to 4 security group IDs, sg-..."
  }
}

variable "ip_family" {
  description = "Addresses of pods and services: ipv4 or ipv6. It cannot change later."
  type        = string
  default     = "ipv4"
  nullable    = false

  validation {
    condition     = contains(["ipv4", "ipv6"], var.ip_family)
    error_message = "ip_family must be ipv4 or ipv6. Got \"${var.ip_family}\"."
  }
}

variable "service_cidr" {
  description = "IPv4 range of the Kubernetes services, /12 to /24, private, and not in use in the VPC or in connected networks. Null lets AWS take 10.100.0.0/16 or 172.20.0.0/16. It cannot change later."
  type        = string
  default     = null

  validation {
    condition     = var.service_cidr == null ? true : var.ip_family == "ipv4" && can(cidrnetmask(var.service_cidr)) && try(tonumber(split("/", var.service_cidr)[1]) >= 12 && tonumber(split("/", var.service_cidr)[1]) <= 24, false) && can(regex("^(10\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.|192\\.168\\.)", var.service_cidr))
    error_message = "service_cidr must be a private IPv4 range from /12 to /24, and only with ip_family ipv4. Got \"${coalesce(var.service_cidr, "null")}\"."
  }
}

variable "api" {
  description = "Who reaches the Kubernetes API over the network. Inside the VPC it is always open for the nodes. from_cidrs, from_prefix_lists and from_security_groups, by your own label, let others in the VPC or in connected networks use it, such as a pipeline or a VPN. public = true opens it to the internet too, only for public_cidrs. IPv6 ranges work with ip_family ipv6. Everybody still has to log in, see access."
  type = object({
    from_cidrs           = optional(map(string), {})
    from_prefix_lists    = optional(map(string), {})
    from_security_groups = optional(map(string), {})
    public               = optional(bool, false)
    public_cidrs         = optional(list(string), [])
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for range in concat(values(var.api.from_cidrs), var.api.public_cidrs) : can(cidrnetmask(range)) || (var.ip_family == "ipv6" && can(cidrhost(range, 0)))])
    error_message = "api.from_cidrs and public_cidrs must be IPv4 ranges such as 10.0.0.0/16. IPv6 ranges need ip_family ipv6."
  }

  validation {
    condition     = alltrue([for id in values(var.api.from_prefix_lists) : can(regex("^pl-[0-9a-f]{8,17}$", id))])
    error_message = "api.from_prefix_lists must be prefix list IDs, pl-..."
  }

  validation {
    condition     = alltrue([for id in values(var.api.from_security_groups) : can(regex("^sg-[0-9a-f]{8,17}$", id))])
    error_message = "api.from_security_groups must be security group IDs, sg-..."
  }

  validation {
    condition     = var.api.public == (length(var.api.public_cidrs) > 0)
    error_message = "api.public = true needs public_cidrs, and public_cidrs need public = true."
  }
}

variable "encryption" {
  description = "Encryption of the Kubernetes data, the disks of the nodes and the logs: customer_key uses kms_key_arn, aws_key uses keys of AWS. The disks of a node group can differ, see node_groups. For the cluster it cannot change later."
  type        = string
  default     = "customer_key"
  nullable    = false

  validation {
    condition     = contains(["customer_key", "aws_key"], var.encryption)
    error_message = "encryption must be customer_key or aws_key. Got \"${var.encryption}\"."
  }
}

variable "kms_key_arn" {
  description = "ARN of your KMS key. Required while encryption is customer_key. It must allow the Auto Scaling role, see the README. Create it with security/kms."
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

variable "deletion_protection" {
  description = "AWS refuses to delete the cluster while this is true."
  type        = bool
  default     = true
  nullable    = false
}

variable "zonal_shift" {
  description = "Lets network/arc move the traffic out of a broken zone."
  type        = bool
  default     = false
  nullable    = false
}

variable "control_plane" {
  description = "Settings of the control plane. tier: standard grows by itself, and tier-xl, tier-2xl, tier-4xl or tier-8xl always hold more room at a much higher price. event_ttl: how long Kubernetes keeps events, 10m to 60m. node_ports: range for services of the type NodePort, 10260 to 32767. finished_pods: how many ended pods stay, 10000 to 12500 (the default of AWS), only with a tier above standard. pack_nodes = true fills nodes before it uses empty ones, which saves money with cluster_autoscaler. pod_scaling_interval: how often Kubernetes looks if an app needs more pods, 10s to 15s (the default of AWS), only with a tier above standard. force_update = true raises kubernetes_version even when the upgrade checks of AWS find a problem. own_egress = true sends webhook and login calls of the control plane through your subnets, such as to a firewall, and cannot go back."
  type = object({
    tier                 = optional(string, "standard")
    event_ttl            = optional(string, null)
    node_ports           = optional(object({ from = number, to = number }), null)
    finished_pods        = optional(number, null)
    pack_nodes           = optional(bool, false)
    force_update         = optional(bool, false)
    own_egress           = optional(bool, false)
    pod_scaling_interval = optional(string, null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = contains(["standard", "tier-xl", "tier-2xl", "tier-4xl", "tier-8xl"], var.control_plane.tier)
    error_message = "control_plane.tier must be standard, tier-xl, tier-2xl, tier-4xl or tier-8xl. Got \"${var.control_plane.tier}\"."
  }

  validation {
    condition     = var.control_plane.event_ttl == null ? true : can(regex("^([1-5][0-9]|60)m$", var.control_plane.event_ttl))
    error_message = "control_plane.event_ttl must be 10m to 60m. Got \"${coalesce(var.control_plane.event_ttl, "null")}\"."
  }

  validation {
    condition     = var.control_plane.node_ports == null ? true : try(var.control_plane.node_ports.from >= 10260 && var.control_plane.node_ports.to <= 32767 && var.control_plane.node_ports.from <= var.control_plane.node_ports.to, false)
    error_message = "control_plane.node_ports must be a range inside 10260 to 32767."
  }

  validation {
    condition     = var.control_plane.finished_pods == null ? true : try(var.control_plane.finished_pods >= 10000 && var.control_plane.finished_pods <= 12500 && (var.control_plane.tier != "standard" || var.control_plane.finished_pods == 12500), false)
    error_message = "control_plane.finished_pods must be 10000 to 12500, and below 12500 it needs a tier above standard. Got ${coalesce(var.control_plane.finished_pods, "null")} with tier ${var.control_plane.tier}."
  }

  validation {
    condition     = var.control_plane.pod_scaling_interval == null ? true : can(regex("^1[0-5]s$", var.control_plane.pod_scaling_interval)) && var.control_plane.tier != "standard"
    error_message = "control_plane.pod_scaling_interval must be 10s to 15s, and needs a tier above standard. Got \"${coalesce(var.control_plane.pod_scaling_interval, "null")}\" with tier ${var.control_plane.tier}."
  }
}

variable "logs" {
  description = "Logs of the control plane, off by default. types: api, audit (who did what), authenticator (who logged in), controllerManager and scheduler. The log group keeps them for retention_in_days and uses the encryption of the module."
  type = object({
    create            = optional(bool, false)
    types             = optional(set(string), ["api", "audit", "authenticator", "controllerManager", "scheduler"])
    retention_in_days = optional(number, 3)
  })
  default  = {}
  nullable = false

  validation {
    condition     = length(var.logs.types) > 0 && length(setsubtract(var.logs.types, ["api", "audit", "authenticator", "controllerManager", "scheduler"])) == 0
    error_message = "logs.types needs at least one of api, audit, authenticator, controllerManager and scheduler."
  }

  validation {
    condition     = contains([0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653], var.logs.retention_in_days)
    error_message = "logs.retention_in_days must be a retention of CloudWatch Logs, such as 1, 3, 7, 30, 90 or 365, or 0 for never expire. Got ${var.logs.retention_in_days}."
  }
}

variable "access" {
  description = "People and pipelines that may use the cluster, by your own label. principal_arn: an IAM role, such as the one of an SSO permission set. permissions: cluster_admin, admin, edit, view or admin_view, each with the namespaces where it counts, and [] for the whole cluster. kubernetes_groups and user_name are for RBAC rules of your own. Whoever makes the cluster gets no hidden rights, so at least one entry is needed."
  type = map(object({
    principal_arn     = string
    permissions       = optional(map(list(string)), {})
    kubernetes_groups = optional(set(string), [])
    user_name         = optional(string, null)
  }))
  nullable = false

  validation {
    condition     = length(var.access) > 0
    error_message = "access needs at least one entry, or nobody can use the cluster."
  }

  validation {
    condition     = alltrue([for entry in values(var.access) : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", entry.principal_arn))])
    error_message = "access principal_arn must be the ARN of an IAM role or user. Invalid: ${join(", ", [for label, entry in var.access : label if !can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:(role|user)/.+$", entry.principal_arn))])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.access) : length(setsubtract(keys(entry.permissions), ["cluster_admin", "admin", "edit", "view", "admin_view"])) == 0 && length(entry.permissions) + length(entry.kubernetes_groups) > 0])
    error_message = "access needs permissions (cluster_admin, admin, edit, view or admin_view) or kubernetes_groups. Invalid: ${join(", ", [for label, entry in var.access : label if !(length(setsubtract(keys(entry.permissions), ["cluster_admin", "admin", "edit", "view", "admin_view"])) == 0 && length(entry.permissions) + length(entry.kubernetes_groups) > 0)])}."
  }

  validation {
    condition     = alltrue([for entry in values(var.access) : alltrue([for group in entry.kubernetes_groups : !startswith(group, "system:")])])
    error_message = "access kubernetes_groups must not start with system:. For an admin use permissions = { cluster_admin = [] }."
  }
}

variable "oidc_provider" {
  description = "Login with another OpenID Connect provider, next to IAM. AWS allows one. name, issuer_url (public, with https), client_id, and which claims hold the user and the groups."
  type = object({
    name            = string
    issuer_url      = string
    client_id       = string
    username_claim  = optional(string, null)
    username_prefix = optional(string, null)
    groups_claim    = optional(string, null)
    groups_prefix   = optional(string, null)
    required_claims = optional(map(string), {})
  })
  default = null

  validation {
    condition     = var.oidc_provider == null ? true : startswith(var.oidc_provider.issuer_url, "https://") && length(var.oidc_provider.client_id) > 0 && can(regex("^[A-Za-z0-9][A-Za-z0-9_-]{0,99}$", var.oidc_provider.name))
    error_message = "oidc_provider needs a name, an issuer_url with https:// and a client_id."
  }
}

variable "node_groups" {
  description = "Groups of nodes by name, at least one. min_size is 1: when the one node fails, its pods stop until a new node runs, and 2 or more turns high availability on. disk.size is in GiB: left out it is 20, for Windows 50, and with disk.snapshot_id the size of the snapshot; set it for an image of your own that is bigger. instance_types: one is easy to change later, several are good for spot. ami_type: null takes Amazon Linux 2023 for ARM or Intel as the first type needs. image_id is your own AMI, which then needs user_data that joins the cluster. user_data is MIME multi-part text for Amazon Linux and TOML for Bottlerocket, not a plain script. newest_image follows new images of Amazon Linux 2023. desired_size counts only at the start. labels and taints decide which pods run here. disk: encryption is customer_key, aws_key or off, null as the module. metadata: imdsv2_only and hop_limit, where 2 lets every pod use the rights of the node. snapshot_id fills the disk for containers of Bottlerocket with images from a snapshot, so that pods start faster. update_percent: how many nodes change at once, or update_count as a number. update_strategy MINIMAL ends old nodes before new ones start, for rare servers such as GPUs. force_update removes pods that refuse to move. repair replaces broken nodes, and repair_settings limits it: how many at once (parallel_), when to stop because too many are broken (stop_above_), and rules for single problems. capacity_reservation uses reserved room, by id or resource_group_arn. placement: group_name of a placement group, and tenancy dedicated for hardware of your own. cpu: cores and threads_per_core for software that is paid by core, and nested_virtualization for virtual machines in pods. cpu_credits is for t types, where standard never costs extra. warm_pool keeps prepared nodes, not with spot or image_id."
  type = map(object({
    instance_types      = list(string)
    subnet_ids          = optional(list(string), null)
    spot                = optional(bool, false)
    min_size            = optional(number, 1)
    max_size            = optional(number, 4)
    desired_size        = optional(number, null)
    ami_type            = optional(string, null)
    image_id            = optional(string, null)
    newest_image        = optional(bool, false)
    release_version     = optional(string, null)
    user_data           = optional(string, null)
    labels              = optional(map(string), {})
    taints              = optional(list(object({ key = string, value = optional(string, null), effect = string })), [])
    security_group_ids  = optional(list(string), [])
    key_name            = optional(string, null)
    detailed_monitoring = optional(bool, false)
    disk = optional(object({
      size        = optional(number, null)
      type        = optional(string, "gp3")
      iops        = optional(number, null)
      throughput  = optional(number, null)
      encryption  = optional(string, null)
      kms_key_arn = optional(string, null)
      device_name = optional(string, null)
      snapshot_id = optional(string, null)
    }), {})
    metadata = optional(object({
      imdsv2_only = optional(bool, true)
      hop_limit   = optional(number, 1)
    }), {})
    update_percent  = optional(number, 33)
    update_count    = optional(number, null)
    update_strategy = optional(string, null)
    force_update    = optional(bool, false)
    repair          = optional(bool, true)
    repair_settings = optional(object({
      parallel_count     = optional(number, null)
      parallel_percent   = optional(number, null)
      stop_above_count   = optional(number, null)
      stop_above_percent = optional(number, null)
      rules              = optional(list(object({ condition = string, reason = string, wait_minutes = number, action = string })), [])
    }), {})
    capacity_reservation = optional(object({
      id                 = optional(string, null)
      resource_group_arn = optional(string, null)
    }), null)
    placement = optional(object({
      group_name = optional(string, null)
      tenancy    = optional(string, "default")
    }), null)
    cpu = optional(object({
      cores                 = optional(number, null)
      threads_per_core      = optional(number, null)
      nested_virtualization = optional(bool, false)
    }), null)
    cpu_credits = optional(string, null)
    warm_pool = optional(object({
      state        = optional(string, "STOPPED")
      min_size     = optional(number, 0)
      max_prepared = optional(number, null)
      reuse        = optional(bool, false)
    }), null)
  }))
  nullable = false

  validation {
    condition     = length(var.node_groups) > 0 && alltrue([for name in keys(var.node_groups) : can(regex("^[a-z][a-z0-9-]{0,30}$", name))])
    error_message = "node_groups needs at least one group, with names of lowercase letters, digits and -, at most 31."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : length(group.instance_types) >= 1 && length(group.instance_types) <= 20 && alltrue([for type in group.instance_types : can(regex("^[a-z0-9-]+\\.[a-z0-9-]+$", type))])])
    error_message = "node_groups instance_types needs 1 to 20 types such as m7g.large. Invalid: ${join(", ", [for name, group in var.node_groups : name if !(length(group.instance_types) >= 1 && length(group.instance_types) <= 20 && alltrue([for type in group.instance_types : can(regex("^[a-z0-9-]+\\.[a-z0-9-]+$", type))]))])}."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.min_size >= 0 && group.max_size >= 1 && group.min_size <= group.max_size && (group.desired_size == null ? true : group.desired_size >= group.min_size && group.desired_size <= group.max_size)])
    error_message = "node_groups min_size must be 0 or more and not above max_size, and desired_size between them. Invalid: ${join(", ", [for name, group in var.node_groups : name if !(group.min_size >= 0 && group.max_size >= 1 && group.min_size <= group.max_size && (group.desired_size == null ? true : group.desired_size >= group.min_size && group.desired_size <= group.max_size))])}."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.ami_type == null ? true : can(regex("^(AL2023|BOTTLEROCKET|WINDOWS)_[A-Za-z0-9_]+$", group.ami_type))])
    error_message = "node_groups ami_type must start with AL2023_, BOTTLEROCKET_ or WINDOWS_, such as AL2023_x86_64_NVIDIA. Amazon Linux 2 has ended."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.image_id == null ? true : can(regex("^ami-[0-9a-f]{8,17}$", group.image_id)) && group.user_data != null && group.ami_type == null && group.release_version == null && !group.newest_image])
    error_message = "node_groups image_id must be an AMI ID, needs user_data that joins the cluster, and cannot be used with ami_type, release_version or newest_image."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : !group.newest_image || (group.release_version == null && (group.ami_type == null || contains(["AL2023_x86_64_STANDARD", "AL2023_ARM_64_STANDARD"], coalesce(group.ami_type, "-"))))])
    error_message = "node_groups newest_image works with the standard images of Amazon Linux 2023, and not with release_version."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : length(group.taints) <= 50 && alltrue([for taint in group.taints : contains(["NO_SCHEDULE", "NO_EXECUTE", "PREFER_NO_SCHEDULE"], taint.effect)])])
    error_message = "node_groups taints need an effect of NO_SCHEDULE, NO_EXECUTE or PREFER_NO_SCHEDULE, at most 50."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : contains(["gp3", "io2"], group.disk.type) && (group.disk.size == null ? true : group.disk.size >= 20 && group.disk.size <= 65536) && (group.disk.iops == null ? group.disk.type != "io2" : group.disk.iops >= (group.disk.type == "io2" ? 100 : 3000) && group.disk.iops <= (group.disk.type == "io2" ? 256000 : 80000)) && (group.disk.iops == null ? true : group.disk.iops <= (group.disk.type == "io2" ? 1000 : 500) * coalesce(group.disk.size, startswith(coalesce(group.ami_type, "-"), "WINDOWS") ? 50 : 20)) && (group.disk.throughput == null ? true : group.disk.type == "gp3" && group.disk.throughput >= 125 && group.disk.throughput <= 2000 && group.disk.throughput <= 0.25 * coalesce(group.disk.iops, 3000))])
    error_message = "node_groups disk must be gp3 or io2 with 20 to 65536 GiB. iops: 3000 to 80000 for gp3 and at most 500 for each GiB, and 100 to 256000 for io2 and at most 1000 for each GiB, where it is required. Raise disk.size for more iops: left out it is 20 GiB, for Windows 50. throughput: 125 to 2000 and at most a quarter of iops (3000 when left out), only for gp3."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.disk.encryption == null ? group.disk.kms_key_arn == null : contains(["customer_key", "aws_key", "off"], group.disk.encryption) && (group.disk.kms_key_arn == null ? group.disk.encryption != "customer_key" || var.encryption == "customer_key" : group.disk.encryption == "customer_key")])
    error_message = "node_groups disk.encryption must be customer_key, aws_key or off. disk.kms_key_arn is only for customer_key, and required when the module itself uses aws_key."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.metadata.hop_limit >= 1 && group.metadata.hop_limit <= 64])
    error_message = "node_groups metadata.hop_limit must be 1 to 64."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.update_percent >= 1 && group.update_percent <= 100])
    error_message = "node_groups update_percent must be 1 to 100."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.warm_pool == null ? true : contains(["STOPPED", "RUNNING", "HIBERNATED"], group.warm_pool.state) && group.warm_pool.min_size >= 0 && !group.spot])
    error_message = "node_groups warm_pool.state must be STOPPED, RUNNING or HIBERNATED, min_size 0 or more, and it does not work with spot."
  }

  validation {
    condition     = alltrue([for group in values(var.node_groups) : group.warm_pool == null ? true : group.image_id == null && !(startswith(coalesce(group.ami_type, "-"), "BOTTLEROCKET") && (group.warm_pool.state == "HIBERNATED" || group.warm_pool.reuse))])
    error_message = "node_groups warm_pool does not work with image_id, and with Bottlerocket not with state HIBERNATED or reuse = true. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.warm_pool == null ? false : !(group.image_id == null && !(startswith(coalesce(group.ami_type, "-"), "BOTTLEROCKET") && (group.warm_pool.state == "HIBERNATED" || group.warm_pool.reuse)))])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.update_count == null ? false : try(floor(group.update_count) != group.update_count || group.update_count < 1 || group.update_count > 100, true)]) == 0
    error_message = "node_groups update_count must be a whole number from 1 to 100. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.update_count == null ? false : try(floor(group.update_count) != group.update_count || group.update_count < 1 || group.update_count > 100, true)])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if !contains(["DEFAULT", "MINIMAL"], coalesce(group.update_strategy, "DEFAULT"))]) == 0
    error_message = "node_groups update_strategy must be DEFAULT or MINIMAL. Invalid: ${join(", ", [for name, group in var.node_groups : name if !contains(["DEFAULT", "MINIMAL"], coalesce(group.update_strategy, "DEFAULT"))])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if(group.repair_settings.parallel_count != null && group.repair_settings.parallel_percent != null) || (group.repair_settings.stop_above_count != null && group.repair_settings.stop_above_percent != null) || (!group.repair && (length(group.repair_settings.rules) > 0 || anytrue([for value in [group.repair_settings.parallel_count, group.repair_settings.parallel_percent, group.repair_settings.stop_above_count, group.repair_settings.stop_above_percent] : value != null])))]) == 0
    error_message = "node_groups repair_settings takes a count or a percent, not both, and needs repair = true. Invalid: ${join(", ", [for name, group in var.node_groups : name if(group.repair_settings.parallel_count != null && group.repair_settings.parallel_percent != null) || (group.repair_settings.stop_above_count != null && group.repair_settings.stop_above_percent != null) || (!group.repair && (length(group.repair_settings.rules) > 0 || anytrue([for value in [group.repair_settings.parallel_count, group.repair_settings.parallel_percent, group.repair_settings.stop_above_count, group.repair_settings.stop_above_percent] : value != null])))])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if anytrue([for value in [group.repair_settings.parallel_count, group.repair_settings.parallel_percent, group.repair_settings.stop_above_count, group.repair_settings.stop_above_percent] : value == null ? false : floor(value) != value || value < 1]) || anytrue([for value in [group.repair_settings.parallel_percent, group.repair_settings.stop_above_percent] : value == null ? false : value > 100])]) == 0
    error_message = "node_groups repair_settings must be whole numbers from 1, and percents at most 100. Invalid: ${join(", ", [for name, group in var.node_groups : name if anytrue([for value in [group.repair_settings.parallel_count, group.repair_settings.parallel_percent, group.repair_settings.stop_above_count, group.repair_settings.stop_above_percent] : value == null ? false : floor(value) != value || value < 1]) || anytrue([for value in [group.repair_settings.parallel_percent, group.repair_settings.stop_above_percent] : value == null ? false : value > 100])])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if anytrue([for rule in group.repair_settings.rules : !contains(["Replace", "Reboot", "NoAction"], rule.action) || rule.wait_minutes % 10 != 0 || rule.wait_minutes < 10 || rule.wait_minutes > 120])]) == 0
    error_message = "node_groups repair_settings.rules need an action of Replace, Reboot or NoAction, and wait_minutes from 10 to 120 in steps of 10. Invalid: ${join(", ", [for name, group in var.node_groups : name if anytrue([for rule in group.repair_settings.rules : !contains(["Replace", "Reboot", "NoAction"], rule.action) || rule.wait_minutes % 10 != 0 || rule.wait_minutes < 10 || rule.wait_minutes > 120])])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.capacity_reservation == null ? false : group.spot || (group.capacity_reservation.id == null) == (group.capacity_reservation.resource_group_arn == null) || !can(regex("^cr-[0-9a-f]{8,17}$", coalesce(group.capacity_reservation.id, "cr-00000000"))) || !can(regex("^arn:aws[a-z-]*:resource-groups:[a-z0-9-]+:[0-9]{12}:group/.+$", coalesce(group.capacity_reservation.resource_group_arn, "arn:aws:resource-groups:x:000000000000:group/x")))]) == 0
    error_message = "node_groups capacity_reservation needs either id (cr-...) or the resource_group_arn of a resource group, and does not work with spot. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.capacity_reservation == null ? false : group.spot || (group.capacity_reservation.id == null) == (group.capacity_reservation.resource_group_arn == null) || !can(regex("^cr-[0-9a-f]{8,17}$", coalesce(group.capacity_reservation.id, "cr-00000000"))) || !can(regex("^arn:aws[a-z-]*:resource-groups:[a-z0-9-]+:[0-9]{12}:group/.+$", coalesce(group.capacity_reservation.resource_group_arn, "arn:aws:resource-groups:x:000000000000:group/x")))])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.cpu == null ? false : (group.cpu.cores == null) != (group.cpu.threads_per_core == null) || (group.cpu.cores == null && !group.cpu.nested_virtualization) || !contains([1, 2], coalesce(group.cpu.threads_per_core, 1)) || coalesce(group.cpu.cores, 1) < 1 || (group.cpu.cores != null && length(group.instance_types) != 1)]) == 0
    error_message = "node_groups cpu needs cores together with threads_per_core (1 or 2) and exactly one entry in instance_types, or nested_virtualization = true. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.cpu == null ? false : (group.cpu.cores == null) != (group.cpu.threads_per_core == null) || (group.cpu.cores == null && !group.cpu.nested_virtualization) || !contains([1, 2], coalesce(group.cpu.threads_per_core, 1)) || coalesce(group.cpu.cores, 1) < 1 || (group.cpu.cores != null && length(group.instance_types) != 1)])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.cpu == null ? false : group.cpu.nested_virtualization && !alltrue([for type in group.instance_types : can(regex("^[a-z]+([7-9]|[1-9][0-9])i[a-z-]*\\.", type))])]) == 0
    error_message = "node_groups cpu.nested_virtualization works only with Intel types from generation 7, such as m7i, c8i or r8i-flex. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.cpu == null ? false : group.cpu.nested_virtualization && !alltrue([for type in group.instance_types : can(regex("^[a-z]+([7-9]|[1-9][0-9])i[a-z-]*\\.", type))])])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.cpu_credits == null ? false : !contains(["standard", "unlimited"], group.cpu_credits) || !alltrue([for type in group.instance_types : can(regex("^t[0-9]", type))])]) == 0
    error_message = "node_groups cpu_credits must be standard or unlimited, and works only with t types. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.cpu_credits == null ? false : !contains(["standard", "unlimited"], group.cpu_credits) || !alltrue([for type in group.instance_types : can(regex("^t[0-9]", type))])])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.placement == null ? false : !contains(["default", "dedicated"], group.placement.tenancy) || (group.placement.group_name == null && group.placement.tenancy == "default") || length(coalesce(group.placement.group_name, "x")) > 255]) == 0
    error_message = "node_groups placement needs a group_name, or tenancy = dedicated. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.placement == null ? false : !contains(["default", "dedicated"], group.placement.tenancy) || (group.placement.group_name == null && group.placement.tenancy == "default") || length(coalesce(group.placement.group_name, "x")) > 255])}."
  }

  validation {
    condition     = length([for name, group in var.node_groups : name if group.disk.snapshot_id == null ? false : !can(regex("^snap-[0-9a-f]{8,17}$", group.disk.snapshot_id)) || !startswith(coalesce(group.ami_type, "-"), "BOTTLEROCKET")]) == 0
    error_message = "node_groups disk.snapshot_id must be snap-... and works only with an ami_type of BOTTLEROCKET, whose images and containers are on a second disk. Invalid: ${join(", ", [for name, group in var.node_groups : name if group.disk.snapshot_id == null ? false : !can(regex("^snap-[0-9a-f]{8,17}$", group.disk.snapshot_id)) || !startswith(coalesce(group.ami_type, "-"), "BOTTLEROCKET")])}."
  }
}

variable "node_role" {
  description = "Role of the nodes. arn is your own, which must trust ec2.amazonaws.com and have the policies AmazonEKSWorkerNodePolicy and AmazonEC2ContainerRegistryPullOnly. managed_policy_arns adds policies to the role that the module makes. Give rights to an app with apps, not here: these are for every node."
  type = object({
    arn                 = optional(string, null)
    managed_policy_arns = optional(list(string), [])
  })
  default = null

  validation {
    condition     = var.node_role == null ? true : (var.node_role.arn == null) == (length(var.node_role.managed_policy_arns) > 0)
    error_message = "node_role needs either arn or managed_policy_arns."
  }

  validation {
    condition     = try(var.node_role.arn, null) == null ? true : can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.node_role.arn)) && length(var.node_role.managed_policy_arns) == 0
    error_message = "node_role.arn must be the ARN of an IAM role, and cannot be used with managed_policy_arns."
  }
}

variable "session_manager" {
  description = "Lets people log in to the nodes with Session Manager, without a key. Who may log in: account-settings/ssm."
  type        = bool
  default     = true
  nullable    = false
}

variable "addons" {
  description = "Add-ons of EKS by a short name. On by default: vpc_cni, kube_proxy, coredns, pod_identity_agent, ebs, snapshot_controller, node_monitoring. Off until you name them: s3, efs, fsx, instance_store, secrets_store, private_ca, cert_manager, cloudwatch, network_flow_monitor, guardduty, adot, sriov_metrics, metrics_server. Any other add-on works with its full name in EKS. enabled = false switches one off. version: null follows the default of AWS for your Kubernetes version, latest the newest, or an exact one. configuration is JSON. namespace installs it in another namespace, and cannot change later. preserve = true leaves its software in the cluster when you take the add-on away. Each add-on that needs rights gets its own role: s3 only for buckets, efs and fsx for file_system_arns, private_ca for certificate_authority_arns, ebs for the disks of this cluster and kms_key_arns. service_accounts, managed_policy_arns and inline_policies add rights of your own."
  type = map(object({
    enabled       = optional(bool, true)
    version       = optional(string, null)
    configuration = optional(string, null)
    namespace     = optional(string, null)
    preserve      = optional(bool, false)
    buckets = optional(map(object({
      arn         = string
      prefix      = optional(string, "")
      write       = optional(bool, false)
      kms_key_arn = optional(string, null)
    })), {})
    file_system_arns           = optional(list(string), [])
    certificate_authority_arns = optional(list(string), [])
    kms_key_arns               = optional(list(string), [])
    service_accounts           = optional(set(string), [])
    managed_policy_arns        = optional(list(string), [])
    inline_policies            = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.addons) : contains(keys(local.addon_catalog), key) || can(regex("^[a-z0-9]+([-_][a-z0-9]+)+$", key))])
    error_message = "addons has unknown names: ${join(", ", [for key in keys(var.addons) : key if !(contains(keys(local.addon_catalog), key) || can(regex("^[a-z0-9]+([-_][a-z0-9]+)+$", key)))])}. Use one of ${join(", ", keys(local.addon_catalog))}, or the full name in EKS, such as kube-state-metrics."
  }

  validation {
    condition     = length(setintersection(keys(var.addons), [for key, addon in local.addon_catalog : addon.name if addon.name != key])) == 0
    error_message = "addons must use the short names ${join(", ", keys(local.addon_catalog))} for these add-ons, not their name in EKS."
  }

  validation {
    condition     = alltrue([for addon in values(var.addons) : addon.version == null ? true : can(regex("^(latest|v[0-9].*)$", addon.version))])
    error_message = "addons version must be null, latest or an exact version such as v1.20.4-eksbuild.1."
  }

  validation {
    condition     = alltrue([for addon in values(var.addons) : addon.configuration == null ? true : can(keys(jsondecode(addon.configuration)))])
    error_message = "addons configuration must be a JSON object, such as jsonencode({ replicaCount = 3 })."
  }

  validation {
    condition     = alltrue([for addon in values(var.addons) : addon.namespace == null ? true : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", addon.namespace))])
    error_message = "addons namespace must be a Kubernetes namespace: lowercase letters, digits and -, at most 63."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : key == "s3" ? !addon.enabled || length(addon.buckets) > 0 : length(addon.buckets) == 0])
    error_message = "addons s3 needs buckets, and only s3 takes them."
  }

  validation {
    condition     = alltrue([for bucket in try(values(var.addons["s3"].buckets), []) : can(regex("^arn:aws[a-z-]*:s3:::[a-z0-9.-]{3,63}$", bucket.arn)) && (bucket.prefix == "" || can(regex("^[^/*?$].*/$", bucket.prefix))) && !strcontains(bucket.prefix, "*")])
    error_message = "addons s3 buckets need the ARN of a bucket, and a prefix that ends with / and has no *."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : contains(["efs", "fsx"], key) ? !addon.enabled || length(addon.file_system_arns) > 0 : length(addon.file_system_arns) == 0])
    error_message = "addons efs and fsx need file_system_arns, and only these two take them."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : alltrue([for arn in addon.file_system_arns : can(regex("^arn:aws[a-z-]*:${key == "efs" ? "elasticfilesystem" : "fsx"}:[a-z0-9-]+:[0-9]{12}:file-system/fs-[0-9a-f]+$", arn))])])
    error_message = "addons file_system_arns must be ARNs of EFS file systems for efs, and of FSx for fsx."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : key == "private_ca" ? !addon.enabled || length(addon.certificate_authority_arns) > 0 : length(addon.certificate_authority_arns) == 0])
    error_message = "addons private_ca needs certificate_authority_arns, and only private_ca takes them."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : length(addon.kms_key_arns) == 0 || key == "ebs"])
    error_message = "addons kms_key_arns is only for ebs. For s3 set kms_key_arn of the bucket."
  }

  validation {
    condition     = alltrue([for key in ["adot", "private_ca"] : !try(var.addons[key].enabled, false) || try(var.addons["cert_manager"].enabled, false)])
    error_message = "addons adot and private_ca need cert_manager. Add cert_manager = {}."
  }

  validation {
    condition     = try(var.addons["pod_identity_agent"].enabled, true)
    error_message = "addons pod_identity_agent must stay on, because the add-ons and apps get their rights through it."
  }

  validation {
    condition     = alltrue([for key, addon in var.addons : length(addon.managed_policy_arns) + length(addon.inline_policies) == 0 || length(addon.service_accounts) + length(try(local.addon_catalog[key].service_accounts, [])) > 0])
    error_message = "addons with managed_policy_arns or inline_policies need service_accounts, because the module does not know who gets the rights."
  }
}

variable "apps" {
  description = "Rights for your apps through Pod Identity, by your own label: pods with this service_account in this namespace get a role of their own. secret_arns and parameter_arns: what the app may read, also with the add-on secrets_store. kms_key_arns: keys of these secrets. role = { arn } uses your own role, which must trust pods.eks.amazonaws.com. target_role_arn is a role in another account. session_tags = false sends no tags about the cluster and pod to IAM, for the error PackedPolicyTooLarge."
  type = map(object({
    namespace           = string
    service_account     = string
    managed_policy_arns = optional(list(string), [])
    inline_policies     = optional(map(string), {})
    secret_arns         = optional(list(string), [])
    parameter_arns      = optional(list(string), [])
    kms_key_arns        = optional(list(string), [])
    role                = optional(object({ arn = string }), null)
    target_role_arn     = optional(string, null)
    session_tags        = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for label, app in var.apps : can(regex("^[a-z][a-z0-9-]{0,30}$", label)) && can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", app.namespace)) && can(regex("^[a-z0-9]([a-z0-9.-]{0,251}[a-z0-9])?$", app.service_account))])
    error_message = "apps needs labels of lowercase letters, digits and -, at most 31, and a valid namespace and service_account."
  }

  validation {
    condition     = length(distinct([for app in values(var.apps) : "${app.namespace}/${app.service_account}"])) == length(var.apps)
    error_message = "apps allows each service_account of a namespace only once."
  }

  validation {
    condition     = alltrue([for app in values(var.apps) : app.role == null ? length(app.managed_policy_arns) + length(app.inline_policies) + length(app.secret_arns) + length(app.parameter_arns) > 0 || app.target_role_arn != null : length(app.managed_policy_arns) + length(app.inline_policies) + length(app.secret_arns) + length(app.parameter_arns) + length(app.kms_key_arns) == 0])
    error_message = "apps needs some rights, or your own role, but not both. Invalid: ${join(", ", [for label, app in var.apps : label if !(app.role == null ? length(app.managed_policy_arns) + length(app.inline_policies) + length(app.secret_arns) + length(app.parameter_arns) > 0 || app.target_role_arn != null : length(app.managed_policy_arns) + length(app.inline_policies) + length(app.secret_arns) + length(app.parameter_arns) + length(app.kms_key_arns) == 0)])}."
  }

  validation {
    condition     = alltrue([for app in values(var.apps) : alltrue([for arn in app.secret_arns : can(regex("^arn:aws[a-z-]*:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:.+$", arn))]) && alltrue([for arn in app.parameter_arns : can(regex("^arn:aws[a-z-]*:ssm:[a-z0-9-]+:[0-9]{12}:parameter/.+$", arn))])])
    error_message = "apps secret_arns must be ARNs of Secrets Manager, and parameter_arns of Parameter Store."
  }
}

variable "cluster_autoscaler" {
  description = "Role for the Cluster Autoscaler, which adds and removes nodes. It may change only the node groups of this cluster. Your pipeline installs the autoscaler itself, with this namespace and service_account. Null makes no role."
  type = object({
    namespace       = optional(string, "kube-system")
    service_account = optional(string, "cluster-autoscaler")
  })
  default = {}
}

variable "fargate_profiles" {
  description = "Pods that run on Fargate in place of your nodes, by name, off by default. Every such pod costs extra. selectors, 1 to 5: the namespace, and labels that must all match. subnet_ids: private ones, null as the cluster."
  type = map(object({
    selectors  = list(object({ namespace = string, labels = optional(map(string), {}) }))
    subnet_ids = optional(list(string), null)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, profile in var.fargate_profiles : can(regex("^[a-z][a-z0-9-]{0,30}$", name)) && !startswith(name, "eks-") && length(profile.selectors) >= 1 && length(profile.selectors) <= 5])
    error_message = "fargate_profiles needs names of lowercase letters, digits and -, not starting with eks-, and 1 to 5 selectors."
  }
}

variable "capabilities" {
  description = "Tools that AWS runs for the cluster, off by default, and paid. argocd deploys apps from Git and needs IAM Identity Center: identity_center_arn, and admins, editors and viewers as IDs of its groups and users. vpc_endpoint_ids makes its page private. ack makes AWS resources from Kubernetes, with the rights that you give it. kro makes own building blocks."
  type = object({
    argocd = optional(object({
      identity_center_arn    = string
      identity_center_region = optional(string, null)
      namespace              = optional(string, null)
      admins                 = optional(object({ groups = optional(set(string), []), users = optional(set(string), []) }), {})
      editors                = optional(object({ groups = optional(set(string), []), users = optional(set(string), []) }), {})
      viewers                = optional(object({ groups = optional(set(string), []), users = optional(set(string), []) }), {})
      vpc_endpoint_ids       = optional(set(string), [])
      managed_policy_arns    = optional(list(string), [])
      inline_policies        = optional(map(string), {})
    }), null)
    ack = optional(object({
      managed_policy_arns = optional(list(string), [])
      inline_policies     = optional(map(string), {})
    }), null)
    kro = optional(object({}), null)
  })
  default  = {}
  nullable = false

  validation {
    condition     = var.capabilities.argocd == null ? true : can(regex("^arn:aws[a-z-]*:sso:::instance/ssoins-[0-9a-f]+$", var.capabilities.argocd.identity_center_arn)) && length(var.capabilities.argocd.admins.groups) + length(var.capabilities.argocd.admins.users) > 0
    error_message = "capabilities.argocd needs the ARN of an IAM Identity Center instance, and at least one group or user in admins."
  }

  validation {
    condition     = var.capabilities.ack == null ? true : length(var.capabilities.ack.managed_policy_arns) + length(var.capabilities.ack.inline_policies) > 0
    error_message = "capabilities.ack needs managed_policy_arns or inline_policies, or it can make nothing."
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

variable "backup" {
  description = "Adds the cluster, its Kubernetes objects and its volumes to an existing AWS Backup plan: plan_id, and role_arn of a role that may back up EKS. Null adds nothing. Create the plan with storage/backup."
  type = object({
    plan_id  = string
    role_arn = string
  })
  default = null

  validation {
    condition     = var.backup == null ? true : try(length(var.backup.plan_id) > 0, false) && can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.backup.role_arn))
    error_message = "backup needs plan_id, and role_arn of an IAM role."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default: set create = true. Keys: api_errors, api_throttled, scheduler_errors, waiting_pods (pods without room for 5 minutes) and database_size (75 percent of the limit). disabled skips single keys, thresholds changes them."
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
  description = "Messages about events, by label, to an SNS topic that allows events.amazonaws.com. events: update_failed and aws_update_failed by default, and update_started, update_succeeded, aws_update_started and aws_update_succeeded. aws_ events are changes that AWS starts by itself. enabled = false pauses it."
  type = map(object({
    sns_topic_arn = string
    events        = optional(set(string), ["update_failed", "aws_update_failed"])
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
    condition     = alltrue([for alert in values(var.alerts) : length(alert.events) > 0 && length(setsubtract(alert.events, keys(local.event_names))) == 0])
    error_message = "alerts events must be at least one of ${join(", ", keys(local.event_names))}."
  }
}
