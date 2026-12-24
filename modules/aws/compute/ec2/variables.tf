variable "application" {
  description = "Application label. First part of the rendered name <application>-<environment>-<name> and the Application tag. Letters, digits, _ and - only; must not start with sg-."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.application))
    error_message = "application is ${jsonencode(var.application)}. Allowed: a non-empty string of letters, digits, _ and - (^[A-Za-z0-9_-]+$, valid for the launch template, Auto Scaling group, IAM role and AWS Backup names)."
  }

  validation {
    condition     = !startswith(lower(var.application), "sg-")
    error_message = "application is ${jsonencode(var.application)}. Allowed: a value that does not start with sg- (the security group name <application>-<environment>-<name>-instance must not start with sg-)."
  }
}

variable "environment" {
  description = "Environment label: dev, staging or prod. A label only; no default or setting depends on it."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment is ${jsonencode(var.environment)}. Allowed values: dev, staging, prod."
  }
}

variable "name" {
  description = "Component name. Last part of the rendered name <application>-<environment>-<name>, which names the launch template, the Auto Scaling group and the instance profile. Letters, digits, _ and - only. The rendered name is at most 100 characters. Renaming replaces the fleet."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]+$", var.name))
    error_message = "name is ${jsonencode(var.name)}. Allowed: a non-empty string of letters, digits, _ and - (^[A-Za-z0-9_-]+$)."
  }

  # V1
  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 100
    error_message = "The rendered name <application>-<environment>-<name> is ${length(var.application) + length(var.environment) + length(var.name) + 2} characters (application ${length(var.application)}, environment ${length(var.environment)}, name ${length(var.name)}). Allowed: at most 100, so every derived name (launch template 125, instance profile 128, Auto Scaling group 255) stays valid without truncation."
  }
}

variable "tags" {
  description = "Additional tags for every resource that accepts tags, including the instances, volumes and network interfaces the launch template creates. At most 46; keys 1 to 128 characters and not starting with aws:; values at most 256 characters. Governance tags (Application, Environment, Name, ManagedBy) win. With backup.create the volumes also carry the Backup tag, so caller tags plus the 5 module tags must stay within 50."
  type        = map(string)
  default     = {}
  nullable    = false

  # V32
  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags has ${length(var.tags)} entries. Allowed: at most 46 (AWS allows 50 per resource and the module adds 4)."
  }

  # V32
  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys ${jsonencode([for key in keys(var.tags) : key if startswith(lower(key), "aws:")])} use the reserved aws: prefix. Allowed: keys that do not start with aws: in any casing."
  }

  # V32
  validation {
    condition     = alltrue([for key, value in var.tags : length(key) >= 1 && length(key) <= 128 && length(value) <= 256])
    error_message = "tags entries ${jsonencode([for key, value in var.tags : key if !(length(key) >= 1 && length(key) <= 128 && length(value) <= 256)])} are too long. Allowed: keys 1 to 128 characters, values at most 256 characters."
  }

  # V32: the launch template tags volumes with the caller tags, the 4 governance tags and Backup.
  validation {
    condition     = !var.backup.create || length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy", "Backup"])) <= 50
    error_message = "tags has ${length(var.tags)} entries and backup.create is true: the volumes would carry ${length(setunion(keys(var.tags), ["Application", "Environment", "Name", "ManagedBy", "Backup"]))} tags. Allowed: at most 50 per volume, so at most 45 caller tags (other than Application, Environment, Name, ManagedBy, Backup) with backup on."
  }
}

variable "kms_key_arn" {
  description = "ARN (or key ID, where the service accepts only that form) of the customer managed KMS key that encrypts every resource this module creates. Required. Create the key with security/kms at the root of your stack and pass its arn. It encrypts the root volume and every data volume the launch template creates, and the backup vault when backup.vault = \"create\". The launch template accepts a key ID, alias or ARN; this module accepts the ARN or key ID only. Symmetric (SYMMETRIC_DEFAULT) keys only: EBS does not support asymmetric keys."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/(mrk-)?[0-9a-f-]+$", var.kms_key_arn)) || can(regex("^[0-9a-f-]{36}$|^mrk-[0-9a-f]{32}$", var.kms_key_arn))
    error_message = "kms_key_arn must be a KMS key ARN or key ID. Aliases and AWS managed keys are not accepted."
  }
}

variable "permissions_boundary_arn" {
  description = "Optional IAM policy ARN set as the permissions boundary of the instance role this module creates (passed to security/iam/role) and of the AWS Backup service role (passed to storage/backup). null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null ? true : can(regex("^arn:aws[a-z-]*:iam::(aws|[0-9]{12}):policy/.+$", var.permissions_boundary_arn)) && length(var.permissions_boundary_arn) >= 20 && length(var.permissions_boundary_arn) <= 2048
    error_message = "permissions_boundary_arn is ${jsonencode(var.permissions_boundary_arn)}. Allowed: null or an IAM policy ARN (arn:<partition>:iam::<aws or account>:policy/<path><name>, 20 to 2,048 characters)."
  }
}

variable "network" {
  description = "Network placement. vpc_id and subnet_ids (for example network/vpc id and subnet_ids[\"private\"]; every subnet must be in vpc_id) are required. security_group_ids are extra caller security groups on the instance network interface (the module's own group is added when security_group.create). associate_public_ip_address is an explicit opt-in, default false."
  type = object({
    vpc_id                      = string
    subnet_ids                  = list(string)
    security_group_ids          = optional(list(string), [])
    associate_public_ip_address = optional(bool, false)
  })
  nullable = false

  # V3
  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.network.vpc_id))
    error_message = "network.vpc_id is ${jsonencode(var.network.vpc_id)}. Allowed: a VPC ID (^vpc-[0-9a-f]{8,17}$)."
  }

  # V3
  validation {
    condition     = try(length(var.network.subnet_ids) >= 1 && length(distinct(var.network.subnet_ids)) == length(var.network.subnet_ids) && alltrue([for id in var.network.subnet_ids : can(regex("^subnet-[0-9a-f]{8,17}$", id))]), false)
    error_message = "network.subnet_ids is ${jsonencode(var.network.subnet_ids)}. Allowed: a non-empty list of unique subnet IDs (^subnet-[0-9a-f]{8,17}$)."
  }

  # V3
  validation {
    condition     = try(length(distinct(var.network.security_group_ids)) == length(var.network.security_group_ids) && alltrue([for id in var.network.security_group_ids : can(regex("^sg-[0-9a-f]{8,17}$", id))]), false)
    error_message = "network.security_group_ids is ${jsonencode(var.network.security_group_ids)}. Allowed: a list of unique security group IDs (^sg-[0-9a-f]{8,17}$)."
  }
}

variable "security_group" {
  description = "Module-owned instance security group <rendered>-instance. create (default true) creates it with no rules: default-deny in both directions. ingress and egress are maps keyed by a stable label (^[a-z][a-z0-9_-]{0,63}$) of { ip_protocol (tcp, udp, icmp, icmpv6, -1 or 0 to 255), from_port, to_port, exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id, description }. Ingress from 0.0.0.0/0 or ::/0 needs allow_public_ingress = true. create = false needs network.security_group_ids and no rules."
  type = object({
    create               = optional(bool, true)
    allow_public_ingress = optional(bool, false)
    ingress = optional(map(object({
      ip_protocol                  = string
      from_port                    = optional(number)
      to_port                      = optional(number)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
      description                  = optional(string)
    })), {})
    egress = optional(map(object({
      ip_protocol                  = string
      from_port                    = optional(number)
      to_port                      = optional(number)
      cidr_ipv4                    = optional(string)
      cidr_ipv6                    = optional(string)
      prefix_list_id               = optional(string)
      referenced_security_group_id = optional(string)
      description                  = optional(string)
    })), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in concat(keys(var.security_group.ingress), keys(var.security_group.egress)) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "security_group rule keys ${jsonencode([for key in concat(keys(var.security_group.ingress), keys(var.security_group.egress)) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,63}$."
  }

  # V6
  validation {
    condition     = var.security_group.create || try(length(var.network.security_group_ids) > 0, false)
    error_message = "security_group.create is false and network.security_group_ids is ${jsonencode(var.network.security_group_ids)}. Allowed: with create = false, at least one caller security group in network.security_group_ids (a launch template with no group falls back to the VPC default group)."
  }

  # V6
  validation {
    condition     = var.security_group.create || length(var.security_group.ingress) + length(var.security_group.egress) == 0
    error_message = "security_group.create is false with ${length(var.security_group.ingress)} ingress and ${length(var.security_group.egress)} egress rules. Allowed: rules only on the group this module creates (create = true)."
  }

  # V7
  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      contains(["-1", "tcp", "udp", "icmp", "icmpv6"], rule.ip_protocol) || try(can(regex("^[0-9]{1,3}$", rule.ip_protocol)) && tonumber(rule.ip_protocol) <= 255, false)
    ])
    error_message = "security_group rules with an invalid ip_protocol: ${jsonencode(merge({ for key, rule in var.security_group.ingress : "ingress.${key}" => rule.ip_protocol if !(contains(["-1", "tcp", "udp", "icmp", "icmpv6"], rule.ip_protocol) || try(can(regex("^[0-9]{1,3}$", rule.ip_protocol)) && tonumber(rule.ip_protocol) <= 255, false)) }, { for key, rule in var.security_group.egress : "egress.${key}" => rule.ip_protocol if !(contains(["-1", "tcp", "udp", "icmp", "icmpv6"], rule.ip_protocol) || try(can(regex("^[0-9]{1,3}$", rule.ip_protocol)) && tonumber(rule.ip_protocol) <= 255, false)) }))}. Allowed: tcp, udp, icmp, icmpv6, -1 (all) or a protocol number 0 to 255."
  }

  # V7
  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      length(compact([rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.referenced_security_group_id])) == 1
    ])
    error_message = "security_group rules without exactly one source or destination: ${jsonencode(concat([for key, rule in var.security_group.ingress : "ingress.${key}" if length(compact([rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.referenced_security_group_id])) != 1], [for key, rule in var.security_group.egress : "egress.${key}" if length(compact([rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.referenced_security_group_id])) != 1]))}. Allowed: exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, referenced_security_group_id per rule."
  }

  # V7
  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      (rule.cidr_ipv4 == null || can(cidrnetmask(rule.cidr_ipv4))) &&
      (rule.cidr_ipv6 == null || try(strcontains(rule.cidr_ipv6, ":") && can(cidrhost(rule.cidr_ipv6, 0)), false)) &&
      (rule.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", rule.prefix_list_id))) &&
      (rule.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", rule.referenced_security_group_id)))
    ])
    error_message = "security_group rules with a malformed source or destination: ${jsonencode(concat([for key, rule in var.security_group.ingress : "ingress.${key}" if !((rule.cidr_ipv4 == null || can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null || try(strcontains(rule.cidr_ipv6, ":") && can(cidrhost(rule.cidr_ipv6, 0)), false)) && (rule.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", rule.referenced_security_group_id))))], [for key, rule in var.security_group.egress : "egress.${key}" if !((rule.cidr_ipv4 == null || can(cidrnetmask(rule.cidr_ipv4))) && (rule.cidr_ipv6 == null || try(strcontains(rule.cidr_ipv6, ":") && can(cidrhost(rule.cidr_ipv6, 0)), false)) && (rule.prefix_list_id == null || can(regex("^pl-[0-9a-f]{8,17}$", rule.prefix_list_id))) && (rule.referenced_security_group_id == null || can(regex("^sg-[0-9a-f]{8,17}$", rule.referenced_security_group_id))))]))}. Allowed: cidr_ipv4 an IPv4 CIDR, cidr_ipv6 an IPv6 CIDR, prefix_list_id ^pl-[0-9a-f]{8,17}$, referenced_security_group_id ^sg-[0-9a-f]{8,17}$."
  }

  # V7: -1 takes no ports; tcp, udp and icmp (and their numbers 6, 17, 1) need both; icmpv6 and other numbers may omit them.
  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      rule.ip_protocol == "-1" ? rule.from_port == null && rule.to_port == null : (contains(["tcp", "udp", "icmp", "6", "17", "1"], rule.ip_protocol) ? rule.from_port != null && rule.to_port != null : true)
    ])
    error_message = "security_group rules with missing or forbidden ports: ${jsonencode(concat([for key, rule in var.security_group.ingress : "ingress.${key}" if !(rule.ip_protocol == "-1" ? rule.from_port == null && rule.to_port == null : (contains(["tcp", "udp", "icmp", "6", "17", "1"], rule.ip_protocol) ? rule.from_port != null && rule.to_port != null : true))], [for key, rule in var.security_group.egress : "egress.${key}" if !(rule.ip_protocol == "-1" ? rule.from_port == null && rule.to_port == null : (contains(["tcp", "udp", "icmp", "6", "17", "1"], rule.ip_protocol) ? rule.from_port != null && rule.to_port != null : true))]))}. Allowed: ip_protocol -1 with no from_port or to_port; tcp, udp and icmp with both from_port and to_port (for icmp the ICMP type and code)."
  }

  # V7: tcp and udp ports 0 to 65535 with from_port <= to_port; icmp and icmpv6 type and code -1 to 255.
  validation {
    condition = alltrue([
      for rule in concat(values(var.security_group.ingress), values(var.security_group.egress)) :
      rule.from_port == null || rule.to_port == null ? true : (
        contains(["icmp", "icmpv6", "1", "58"], rule.ip_protocol)
        ? rule.from_port >= -1 && rule.from_port <= 255 && rule.to_port >= -1 && rule.to_port <= 255
        : rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port
      )
    ])
    error_message = "security_group rules with an invalid port range: ${jsonencode(merge({ for key, rule in var.security_group.ingress : "ingress.${key}" => [rule.from_port, rule.to_port] if !(rule.from_port == null || rule.to_port == null ? true : (contains(["icmp", "icmpv6", "1", "58"], rule.ip_protocol) ? rule.from_port >= -1 && rule.from_port <= 255 && rule.to_port >= -1 && rule.to_port <= 255 : rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port)) }, { for key, rule in var.security_group.egress : "egress.${key}" => [rule.from_port, rule.to_port] if !(rule.from_port == null || rule.to_port == null ? true : (contains(["icmp", "icmpv6", "1", "58"], rule.ip_protocol) ? rule.from_port >= -1 && rule.from_port <= 255 && rule.to_port >= -1 && rule.to_port <= 255 : rule.from_port >= 0 && rule.to_port <= 65535 && rule.from_port <= rule.to_port && floor(rule.from_port) == rule.from_port && floor(rule.to_port) == rule.to_port)) }))}. Allowed: whole ports 0 to 65535 with from_port <= to_port; for icmp and icmpv6 a type and code from -1 to 255."
  }

  # V30
  validation {
    condition     = var.security_group.allow_public_ingress || alltrue([for rule in values(var.security_group.ingress) : !endswith(coalesce(rule.cidr_ipv4, rule.cidr_ipv6, "none"), "/0")])
    error_message = "security_group.ingress rules ${jsonencode([for key, rule in var.security_group.ingress : key if endswith(coalesce(rule.cidr_ipv4, rule.cidr_ipv6, "none"), "/0")])} open the instances to the internet (0.0.0.0/0 or ::/0) and allow_public_ingress is false. Allowed: set security_group.allow_public_ingress = true to opt in, or narrow the CIDR."
  }
}

variable "image" {
  description = "AMI, exactly one of id (ami-...) or ssm_parameter_name (a String parameter whose value is an AMI ID, for example /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64). Resolved to an AMI ID at plan; the launch template always stores the ID, so a new parameter value shows as a new template version."
  type = object({
    id                 = optional(string)
    ssm_parameter_name = optional(string)
  })
  nullable = false

  # V8
  validation {
    condition     = (var.image.id == null) != (var.image.ssm_parameter_name == null)
    error_message = "image has id ${jsonencode(var.image.id)} and ssm_parameter_name ${jsonencode(var.image.ssm_parameter_name)}. Allowed: exactly one of the two."
  }

  # V8
  validation {
    condition     = (var.image.id == null || can(regex("^ami-[0-9a-f]{8,17}$", var.image.id))) && (var.image.ssm_parameter_name == null || try(startswith(var.image.ssm_parameter_name, "/") && length(var.image.ssm_parameter_name) <= 2048, false))
    error_message = "image has id ${jsonencode(var.image.id)} and ssm_parameter_name ${jsonencode(var.image.ssm_parameter_name)}. Allowed: id matching ^ami-[0-9a-f]{8,17}$; ssm_parameter_name a parameter path starting with / (at most 2,048 characters)."
  }
}

variable "instance" {
  description = "Instance settings. types: one or more instance types (default [\"t3.micro\"]); types[0] goes in the launch template, more than one (or any purchase setting) makes the group use a mixed instances policy. key_name: an existing key pair (access is SSM Session Manager by default). user_data: plain text, base64-encoded by the module, at most 16 KB encoded; never put secrets in it (it is stored in the launch template and in state). ebs_optimized: null keeps the instance type default. detailed_monitoring: 1-minute EC2 metrics, default false (cost). cpu_credits: standard or unlimited for burstable types, null keeps the default."
  type = object({
    types               = optional(list(string), ["t3.micro"])
    key_name            = optional(string)
    user_data           = optional(string)
    ebs_optimized       = optional(bool)
    detailed_monitoring = optional(bool, false)
    cpu_credits         = optional(string)
  })
  default  = {}
  nullable = false

  # V11
  validation {
    condition     = length(var.instance.types) >= 1 && length(distinct(var.instance.types)) == length(var.instance.types) && alltrue([for type in var.instance.types : can(regex("^[a-z0-9-]+\\.[a-z0-9]+$", type))])
    error_message = "instance.types is ${jsonencode(var.instance.types)}. Allowed: a non-empty list of unique instance types such as t3.micro (^[a-z0-9-]+\\.[a-z0-9]+$)."
  }

  # V14
  validation {
    condition     = var.instance.user_data == null || length(base64encode(coalesce(var.instance.user_data, " "))) <= 16384
    error_message = "instance.user_data is ${length(base64encode(coalesce(var.instance.user_data, " ")))} characters after base64 encoding. Allowed: at most 16,384 (16 KB). Move large scripts to S3 or SSM documents and fetch them at boot."
  }

  # V11
  validation {
    condition     = var.instance.cpu_credits == null || contains(["standard", "unlimited"], coalesce(var.instance.cpu_credits, "standard"))
    error_message = "instance.cpu_credits is ${jsonencode(var.instance.cpu_credits)}. Allowed: null, standard or unlimited."
  }
}

variable "root_volume" {
  description = "Root volume. Always encrypted with kms_key_arn and deleted on termination. size: GiB, null keeps the AMI snapshot size. type: standard, gp2, gp3 (default), io1 or io2 (HDD types cannot boot). iops: io1 and io2 (required) and gp3 only. throughput: gp3 only, 125 to 2,000 MiB/s."
  type = object({
    size       = optional(number)
    type       = optional(string, "gp3")
    iops       = optional(number)
    throughput = optional(number)
  })
  default  = {}
  nullable = false

  # V12
  validation {
    condition     = contains(["standard", "gp2", "gp3", "io1", "io2"], var.root_volume.type)
    error_message = "root_volume.type is ${jsonencode(var.root_volume.type)}. Allowed: standard, gp2, gp3, io1, io2 (st1 and sc1 HDD volumes cannot be boot volumes)."
  }

  # V12
  validation {
    condition = !contains(["standard", "gp2", "gp3", "io1", "io2"], var.root_volume.type) || (
      contains(["io1", "io2"], var.root_volume.type)
      ? try(var.root_volume.iops >= 100 && var.root_volume.iops <= (var.root_volume.type == "io1" ? 64000 : 256000) && floor(var.root_volume.iops) == var.root_volume.iops, false)
      : (var.root_volume.type == "gp3" ? var.root_volume.iops == null || try(var.root_volume.iops >= 3000 && var.root_volume.iops <= 80000 && floor(var.root_volume.iops) == var.root_volume.iops, false) : var.root_volume.iops == null)
    )
    error_message = "root_volume has type ${jsonencode(var.root_volume.type)} and iops ${jsonencode(var.root_volume.iops)}. Allowed: iops required for io1 (100 to 64,000) and io2 (100 to 256,000), optional for gp3 (3,000 to 80,000), and not set for standard or gp2."
  }

  # V12
  validation {
    condition     = var.root_volume.throughput == null || (var.root_volume.type == "gp3" && try(var.root_volume.throughput >= 125 && var.root_volume.throughput <= 2000 && floor(var.root_volume.throughput) == var.root_volume.throughput, false))
    error_message = "root_volume has type ${jsonencode(var.root_volume.type)} and throughput ${jsonencode(var.root_volume.throughput)}. Allowed: throughput only for gp3, a whole number from 125 to 2,000 MiB/s."
  }

  # V12
  validation {
    condition     = var.root_volume.size == null || !contains(["standard", "gp2", "gp3", "io1", "io2"], var.root_volume.type) || try(var.root_volume.size >= lookup({ standard = 1, gp2 = 1, gp3 = 1, io1 = 4, io2 = 4 }, var.root_volume.type) && var.root_volume.size <= lookup({ standard = 1024, gp2 = 16384, gp3 = 65536, io1 = 16384, io2 = 65536 }, var.root_volume.type) && floor(var.root_volume.size) == var.root_volume.size, false)
    error_message = "root_volume has type ${jsonencode(var.root_volume.type)} and size ${jsonencode(var.root_volume.size)}. Allowed: null (AMI size) or whole GiB within the type range: standard 1 to 1,024, gp2 1 to 16,384, gp3 1 to 65,536, io1 4 to 16,384, io2 4 to 65,536."
  }
}

variable "data_volumes" {
  description = "Extra EBS volumes created with each instance, keyed by a stable label (^[a-z][a-z0-9_-]{0,63}$). Each { device_name (unique, not the AMI root device), size (GiB), type (standard, gp2, gp3 default, io1, io2, st1, sc1), iops, throughput, delete_on_termination (default true) }. Always encrypted with kms_key_arn; no snapshot source. They live and die with the instance: keep durable data elsewhere."
  type = map(object({
    device_name           = string
    size                  = number
    type                  = optional(string, "gp3")
    iops                  = optional(number)
    throughput            = optional(number)
    delete_on_termination = optional(bool, true)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.data_volumes) : can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])
    error_message = "data_volumes keys ${jsonencode([for key in keys(var.data_volumes) : key if !can(regex("^[a-z][a-z0-9_-]{0,63}$", key))])} are invalid. Allowed: ^[a-z][a-z0-9_-]{0,63}$."
  }

  # V12
  validation {
    condition     = alltrue([for volume in values(var.data_volumes) : contains(["standard", "gp2", "gp3", "io1", "io2", "st1", "sc1"], volume.type)])
    error_message = "data_volumes with an invalid type: ${jsonencode({ for key, volume in var.data_volumes : key => volume.type if !contains(["standard", "gp2", "gp3", "io1", "io2", "st1", "sc1"], volume.type) })}. Allowed: standard, gp2, gp3, io1, io2, st1, sc1."
  }

  # V12
  validation {
    condition = alltrue([
      for volume in values(var.data_volumes) :
      contains(["io1", "io2"], volume.type)
      ? try(volume.iops >= 100 && volume.iops <= (volume.type == "io1" ? 64000 : 256000) && floor(volume.iops) == volume.iops, false)
      : (volume.type == "gp3" ? volume.iops == null || try(volume.iops >= 3000 && volume.iops <= 80000 && floor(volume.iops) == volume.iops, false) : volume.iops == null)
    ])
    error_message = "data_volumes with invalid iops: ${jsonencode({ for key, volume in var.data_volumes : key => { type = volume.type, iops = volume.iops } if !(contains(["io1", "io2"], volume.type) ? try(volume.iops >= 100 && volume.iops <= (volume.type == "io1" ? 64000 : 256000) && floor(volume.iops) == volume.iops, false) : (volume.type == "gp3" ? volume.iops == null || try(volume.iops >= 3000 && volume.iops <= 80000 && floor(volume.iops) == volume.iops, false) : volume.iops == null)) })}. Allowed: iops required for io1 (100 to 64,000) and io2 (100 to 256,000), optional for gp3 (3,000 to 80,000), and not set for other types."
  }

  # V12
  validation {
    condition     = alltrue([for volume in values(var.data_volumes) : volume.throughput == null || (volume.type == "gp3" && try(volume.throughput >= 125 && volume.throughput <= 2000 && floor(volume.throughput) == volume.throughput, false))])
    error_message = "data_volumes with invalid throughput: ${jsonencode({ for key, volume in var.data_volumes : key => { type = volume.type, throughput = volume.throughput } if !(volume.throughput == null || (volume.type == "gp3" && try(volume.throughput >= 125 && volume.throughput <= 2000 && floor(volume.throughput) == volume.throughput, false))) })}. Allowed: throughput only for gp3, a whole number from 125 to 2,000 MiB/s."
  }

  # V12: st1 and sc1 start at 125 GiB.
  validation {
    condition = alltrue([
      for volume in values(var.data_volumes) :
      !contains(["standard", "gp2", "gp3", "io1", "io2", "st1", "sc1"], volume.type) || try(volume.size >= lookup({ standard = 1, gp2 = 1, gp3 = 1, io1 = 4, io2 = 4, st1 = 125, sc1 = 125 }, volume.type) && volume.size <= lookup({ standard = 1024, gp2 = 16384, gp3 = 65536, io1 = 16384, io2 = 65536, st1 = 16384, sc1 = 16384 }, volume.type) && floor(volume.size) == volume.size, false)
    ])
    error_message = "data_volumes with an invalid size: ${jsonencode({ for key, volume in var.data_volumes : key => { type = volume.type, size = volume.size } if contains(["standard", "gp2", "gp3", "io1", "io2", "st1", "sc1"], volume.type) && !try(volume.size >= lookup({ standard = 1, gp2 = 1, gp3 = 1, io1 = 4, io2 = 4, st1 = 125, sc1 = 125 }, volume.type) && volume.size <= lookup({ standard = 1024, gp2 = 16384, gp3 = 65536, io1 = 16384, io2 = 65536, st1 = 16384, sc1 = 16384 }, volume.type) && floor(volume.size) == volume.size, false) })}. Allowed: whole GiB within the type range: standard 1 to 1,024, gp2 1 to 16,384, gp3 1 to 65,536, io1 4 to 16,384, io2 4 to 65,536, st1 and sc1 125 to 16,384."
  }

  # V13
  validation {
    condition     = try(length(distinct([for volume in values(var.data_volumes) : volume.device_name])) == length(var.data_volumes) && alltrue([for volume in values(var.data_volumes) : length(volume.device_name) > 0]), false)
    error_message = "data_volumes device names ${jsonencode({ for key, volume in var.data_volumes : key => volume.device_name })} are not unique or are empty. Allowed: one distinct, non-empty device_name per volume."
  }
}

variable "metadata" {
  description = "Instance metadata service. http_tokens is fixed to required (IMDSv2 only) and is not an input. http_endpoint: enabled (default) or disabled. hop_limit: 1 (default) to 64; use 2 for container hosts. instance_tags: disabled (default) or enabled (tags readable from IMDS)."
  type = object({
    http_endpoint = optional(string, "enabled")
    hop_limit     = optional(number, 1)
    instance_tags = optional(string, "disabled")
  })
  default  = {}
  nullable = false

  # V15
  validation {
    condition     = var.metadata.hop_limit >= 1 && var.metadata.hop_limit <= 64 && floor(var.metadata.hop_limit) == var.metadata.hop_limit
    error_message = "metadata.hop_limit is ${var.metadata.hop_limit}. Allowed: a whole number from 1 to 64."
  }

  # V15
  validation {
    condition     = contains(["enabled", "disabled"], var.metadata.http_endpoint) && contains(["enabled", "disabled"], var.metadata.instance_tags)
    error_message = "metadata has http_endpoint ${jsonencode(var.metadata.http_endpoint)} and instance_tags ${jsonencode(var.metadata.instance_tags)}. Allowed for each: enabled or disabled."
  }
}

variable "instance_profile" {
  description = "Instance role and profile. role_name = null (default) creates the role <rendered> through security/iam/role, trusting ec2.amazonaws.com, with managed_policy_arns (null: { ssm = AmazonSSMManagedInstanceCore }; {} for none) and inline_policies (name to JSON); policies attached elsewhere are removed. role_name set uses that existing role, whose trust policy must name ec2.amazonaws.com; managed_policy_arns and inline_policies must then be unset. path is the IAM path of the profile and of the created role."
  type = object({
    role_name           = optional(string)
    managed_policy_arns = optional(map(string))
    inline_policies     = optional(map(string), {})
    path                = optional(string, "/")
  })
  default  = {}
  nullable = false

  # V28
  validation {
    condition     = var.instance_profile.role_name == null || (var.instance_profile.managed_policy_arns == null && length(var.instance_profile.inline_policies) == 0)
    error_message = "instance_profile.role_name is ${jsonencode(var.instance_profile.role_name)} with managed_policy_arns ${jsonencode(var.instance_profile.managed_policy_arns)} and inline policies ${jsonencode(keys(var.instance_profile.inline_policies))}. Allowed: with an existing role, no managed_policy_arns and no inline_policies (the module never attaches policies to a role it does not own)."
  }

  validation {
    condition     = var.instance_profile.role_name == null || can(regex("^[A-Za-z0-9+=,.@_-]{1,64}$", var.instance_profile.role_name))
    error_message = "instance_profile.role_name is ${jsonencode(var.instance_profile.role_name)}. Allowed: null or an IAM role name (1 to 64 of letters, digits and + = , . @ _ -), not an ARN."
  }

  validation {
    condition     = length(var.instance_profile.path) <= 512 && can(regex("^/$|^/[!-~]+/$", var.instance_profile.path))
    error_message = "instance_profile.path is ${jsonencode(var.instance_profile.path)}. Allowed: / or a path that starts and ends with / with printable ASCII between, at most 512 characters."
  }
}

variable "placement" {
  description = "Placement. group_name: an existing placement group name; the module does not create one. null (default) uses none."
  type = object({
    group_name = optional(string)
  })
  default  = {}
  nullable = false
}

variable "group" {
  description = "Auto Scaling group. min_size 2, max_size 4 by default; desired_capacity null leaves capacity to the group and to scaling policies (Terraform does not reset it). health_check_type null derives ELB when target_group_arns is set, else EC2. health_check_grace_period 300 s. termination_policies [] uses Default. max_instance_lifetime null or 0 (off), or 86400 to 31536000 s. group_metrics: 1-minute group metrics (free); the default enables the 8 core metrics. service_linked_role_arn: a custom-suffix Auto Scaling service-linked role, null uses AWSServiceRoleForAutoScaling."
  type = object({
    min_size                  = optional(number, 2)
    max_size                  = optional(number, 4)
    desired_capacity          = optional(number)
    health_check_type         = optional(string)
    health_check_grace_period = optional(number, 300)
    default_instance_warmup   = optional(number)
    termination_policies      = optional(list(string), [])
    protect_from_scale_in     = optional(bool, false)
    max_instance_lifetime     = optional(number)
    wait_for_capacity_timeout = optional(string, "10m")
    group_metrics = optional(list(string), [
      "GroupMinSize",
      "GroupMaxSize",
      "GroupDesiredCapacity",
      "GroupInServiceInstances",
      "GroupPendingInstances",
      "GroupStandbyInstances",
      "GroupTerminatingInstances",
      "GroupTotalInstances",
    ])
    service_linked_role_arn = optional(string)
  })
  default  = {}
  nullable = false

  # V16
  validation {
    condition = (
      var.group.min_size >= 0 && floor(var.group.min_size) == var.group.min_size &&
      var.group.max_size >= var.group.min_size && floor(var.group.max_size) == var.group.max_size &&
      (var.group.desired_capacity == null || try(var.group.desired_capacity >= var.group.min_size && var.group.desired_capacity <= var.group.max_size && floor(var.group.desired_capacity) == var.group.desired_capacity, false))
    )
    error_message = "group has min_size ${var.group.min_size}, max_size ${var.group.max_size} and desired_capacity ${jsonencode(var.group.desired_capacity)}. Allowed: whole numbers with 0 <= min_size <= max_size and desired_capacity null or within [min_size, max_size]."
  }

  # V17
  validation {
    condition     = var.group.max_instance_lifetime == null || try(var.group.max_instance_lifetime == 0 || (var.group.max_instance_lifetime >= 86400 && var.group.max_instance_lifetime <= 31536000 && floor(var.group.max_instance_lifetime) == var.group.max_instance_lifetime), false)
    error_message = "group.max_instance_lifetime is ${jsonencode(var.group.max_instance_lifetime)}. Allowed: null or 0 (no limit), or whole seconds from 86400 (1 day) to 31536000 (365 days)."
  }

  # V18
  validation {
    condition     = alltrue([for policy in var.group.termination_policies : contains(["OldestInstance", "NewestInstance", "OldestLaunchConfiguration", "ClosestToNextInstanceHour", "OldestLaunchTemplate", "AllocationStrategy", "Default"], policy)])
    error_message = "group.termination_policies has ${jsonencode([for policy in var.group.termination_policies : policy if !contains(["OldestInstance", "NewestInstance", "OldestLaunchConfiguration", "ClosestToNextInstanceHour", "OldestLaunchTemplate", "AllocationStrategy", "Default"], policy)])}. Allowed: OldestInstance, NewestInstance, OldestLaunchConfiguration, ClosestToNextInstanceHour, OldestLaunchTemplate, AllocationStrategy, Default (custom Lambda termination policies are not supported)."
  }

  # V19
  validation {
    condition     = (var.group.health_check_type == null || contains(["EC2", "ELB"], coalesce(var.group.health_check_type, "EC2"))) && var.group.health_check_grace_period >= 0 && floor(var.group.health_check_grace_period) == var.group.health_check_grace_period
    error_message = "group has health_check_type ${jsonencode(var.group.health_check_type)} and health_check_grace_period ${var.group.health_check_grace_period}. Allowed: health_check_type null (derived), EC2 or ELB; health_check_grace_period whole seconds >= 0."
  }

  # V27
  validation {
    condition     = var.group.service_linked_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/aws-service-role/autoscaling\\.amazonaws\\.com(\\.cn)?/AWSServiceRoleForAutoScaling(_[A-Za-z0-9+=,.@-]{1,59})?$", var.group.service_linked_role_arn))
    error_message = "group.service_linked_role_arn is ${jsonencode(var.group.service_linked_role_arn)}. Allowed: null or arn:<partition>:iam::<account>:role/aws-service-role/autoscaling.amazonaws.com/AWSServiceRoleForAutoScaling with an optional _<suffix>."
  }
}

variable "ha" {
  description = "High availability. multi_az = true (default): the subnets span at least 2 Availability Zones and group.min_size is at least 2. multi_az = false: every subnet is in one AZ (a single instance is min_size = max_size = 1). az_distribution: balanced-best-effort (default), balanced-only or reservations-then-balanced (needs capacity_reservation ids or resource group ARNs)."
  type = object({
    multi_az        = optional(bool, true)
    az_distribution = optional(string, "balanced-best-effort")
  })
  default  = {}
  nullable = false

  # V5 (the AZ spread itself is checked on the subnets by a precondition on the group)
  validation {
    condition     = !var.ha.multi_az || (var.group.min_size >= 2 && try(length(var.network.subnet_ids) >= 2, false))
    error_message = "ha.multi_az is true with group.min_size ${var.group.min_size} and ${try(length(var.network.subnet_ids), 0)} subnets. Allowed: with multi_az, min_size >= 2 and at least 2 subnets in different AZs; for a single instance set ha.multi_az = false."
  }

  # V22
  validation {
    condition     = contains(["balanced-only", "balanced-best-effort", "reservations-then-balanced"], var.ha.az_distribution) && (var.ha.az_distribution != "reservations-then-balanced" || length(var.capacity_reservation.ids) + length(var.capacity_reservation.resource_group_arns) > 0)
    error_message = "ha.az_distribution is ${jsonencode(var.ha.az_distribution)} with ${length(var.capacity_reservation.ids)} capacity reservation IDs and ${length(var.capacity_reservation.resource_group_arns)} resource group ARNs. Allowed: balanced-only, balanced-best-effort or reservations-then-balanced; reservations-then-balanced needs capacity_reservation.ids or resource_group_arns."
  }
}

variable "purchase" {
  description = "Purchase options, applied through a mixed instances policy. All null (default): pure On-Demand. on_demand_percentage_above_base below 100 adds a Spot share. Null fields keep the AWS defaults (base 0, percentage 100, On-Demand lowest-price or prioritized, Spot price-capacity-optimized per provider)."
  type = object({
    on_demand_base_capacity         = optional(number)
    on_demand_percentage_above_base = optional(number)
    on_demand_allocation_strategy   = optional(string)
    spot_allocation_strategy        = optional(string)
    spot_instance_pools             = optional(number)
    spot_max_price                  = optional(string)
  })
  default  = {}
  nullable = false

  # V26
  validation {
    condition     = (var.purchase.on_demand_base_capacity == null || try(var.purchase.on_demand_base_capacity >= 0 && floor(var.purchase.on_demand_base_capacity) == var.purchase.on_demand_base_capacity, false)) && (var.purchase.on_demand_percentage_above_base == null || try(var.purchase.on_demand_percentage_above_base >= 0 && var.purchase.on_demand_percentage_above_base <= 100 && floor(var.purchase.on_demand_percentage_above_base) == var.purchase.on_demand_percentage_above_base, false))
    error_message = "purchase has on_demand_base_capacity ${jsonencode(var.purchase.on_demand_base_capacity)} and on_demand_percentage_above_base ${jsonencode(var.purchase.on_demand_percentage_above_base)}. Allowed: base a whole number >= 0; percentage a whole number from 0 to 100."
  }

  # V26
  validation {
    condition     = (var.purchase.on_demand_allocation_strategy == null || contains(["lowest-price", "prioritized"], coalesce(var.purchase.on_demand_allocation_strategy, "prioritized"))) && (var.purchase.spot_allocation_strategy == null || contains(["lowest-price", "capacity-optimized", "capacity-optimized-prioritized", "price-capacity-optimized"], coalesce(var.purchase.spot_allocation_strategy, "lowest-price")))
    error_message = "purchase has on_demand_allocation_strategy ${jsonencode(var.purchase.on_demand_allocation_strategy)} and spot_allocation_strategy ${jsonencode(var.purchase.spot_allocation_strategy)}. Allowed: On-Demand lowest-price or prioritized; Spot lowest-price, capacity-optimized, capacity-optimized-prioritized or price-capacity-optimized."
  }

  # V26
  validation {
    condition     = var.purchase.spot_instance_pools == null || (var.purchase.spot_allocation_strategy == "lowest-price" && try(var.purchase.spot_instance_pools >= 1 && var.purchase.spot_instance_pools <= 20 && floor(var.purchase.spot_instance_pools) == var.purchase.spot_instance_pools, false))
    error_message = "purchase has spot_instance_pools ${jsonencode(var.purchase.spot_instance_pools)} with spot_allocation_strategy ${jsonencode(var.purchase.spot_allocation_strategy)}. Allowed: spot_instance_pools (1 to 20) only with spot_allocation_strategy = \"lowest-price\"."
  }
}

variable "target_group_arns" {
  description = "Load balancer target groups the instances register with: label to target group ARN (for example from network/load-balancer), attached as traffic sources of type elbv2. Same account, Region and VPC as the group; at most 50. The caller adds an ingress rule from the load balancer security group (security_group.ingress with referenced_security_group_id)."
  type        = map(string)
  default     = {}
  nullable    = false

  # V20
  validation {
    condition     = length(var.target_group_arns) <= 50 && alltrue([for arn in values(var.target_group_arns) : can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/.+$", arn))])
    error_message = "target_group_arns has ${length(var.target_group_arns)} entries; invalid: ${jsonencode([for key, arn in var.target_group_arns : key if !can(regex("^arn:aws[a-z-]*:elasticloadbalancing:[a-z0-9-]+:[0-9]{12}:targetgroup/.+$", arn))])}. Allowed: at most 50 target group ARNs (arn:<partition>:elasticloadbalancing:<region>:<account>:targetgroup/<name>/<id>)."
  }
}

variable "capacity_reservation" {
  description = "Capacity Reservation preference of the group (reference only; the module creates no reservation). preference null (default) omits the setting; otherwise default, capacity-reservations-only, capacity-reservations-first or none. ids (cr-...) or resource_group_arns (not both) target specific reservations and need preference capacity-reservations-only or capacity-reservations-first."
  type = object({
    preference          = optional(string)
    ids                 = optional(list(string), [])
    resource_group_arns = optional(list(string), [])
  })
  default  = {}
  nullable = false

  # V23
  validation {
    condition     = var.capacity_reservation.preference == null || contains(["default", "capacity-reservations-only", "capacity-reservations-first", "none"], coalesce(var.capacity_reservation.preference, "none"))
    error_message = "capacity_reservation.preference is ${jsonencode(var.capacity_reservation.preference)}. Allowed: null, default, capacity-reservations-only, capacity-reservations-first or none."
  }

  # V23
  validation {
    condition     = length(var.capacity_reservation.ids) == 0 || length(var.capacity_reservation.resource_group_arns) == 0
    error_message = "capacity_reservation has ${length(var.capacity_reservation.ids)} ids and ${length(var.capacity_reservation.resource_group_arns)} resource_group_arns. Allowed: ids or resource_group_arns, not both."
  }

  # V23
  validation {
    condition     = alltrue([for id in var.capacity_reservation.ids : can(regex("^cr-[0-9a-f]{8,17}$", id))]) && alltrue([for arn in var.capacity_reservation.resource_group_arns : can(regex("^arn:aws[a-z-]*:resource-groups:[a-z0-9-]+:[0-9]{12}:group/.+$", arn))])
    error_message = "capacity_reservation has ids ${jsonencode(var.capacity_reservation.ids)} and resource_group_arns ${jsonencode(var.capacity_reservation.resource_group_arns)}. Allowed: ids matching ^cr-[0-9a-f]{8,17}$; resource group ARNs arn:<partition>:resource-groups:<region>:<account>:group/<name>."
  }

  # V23
  validation {
    condition     = length(var.capacity_reservation.ids) + length(var.capacity_reservation.resource_group_arns) == 0 || contains(["capacity-reservations-only", "capacity-reservations-first"], coalesce(var.capacity_reservation.preference, "none"))
    error_message = "capacity_reservation targets reservations with preference ${jsonencode(var.capacity_reservation.preference)}. Allowed: ids or resource_group_arns only with preference capacity-reservations-only or capacity-reservations-first."
  }
}

variable "instance_refresh" {
  description = "Rolling instance refresh started by every launch template change (the group pins a numbered version, so auto rollback works). enabled (default true) is the switch. min_healthy_percentage 90 and max_healthy_percentage 100 (AWS defaults; with one instance this replaces it with downtime); max minus min at most 100. instance_warmup null uses the group default. auto_rollback true. checkpoint_percentages strictly ascending ending in 100; checkpoint_delay 0 to 172800 s, only with checkpoint_percentages. scale_in_protected_instances and standby_instances: Ignore (default). alarm_names: CloudWatch alarms that stop and roll back the refresh."
  type = object({
    enabled                      = optional(bool, true)
    min_healthy_percentage       = optional(number, 90)
    max_healthy_percentage       = optional(number, 100)
    instance_warmup              = optional(number)
    auto_rollback                = optional(bool, true)
    skip_matching                = optional(bool, false)
    checkpoint_percentages       = optional(list(number))
    checkpoint_delay             = optional(number)
    scale_in_protected_instances = optional(string, "Ignore")
    standby_instances            = optional(string, "Ignore")
    alarm_names                  = optional(list(string), [])
  })
  default  = {}
  nullable = false

  # V24
  validation {
    condition     = var.instance_refresh.min_healthy_percentage >= 0 && var.instance_refresh.min_healthy_percentage <= 100 && var.instance_refresh.max_healthy_percentage >= 100 && var.instance_refresh.max_healthy_percentage <= 200
    error_message = "instance_refresh has min_healthy_percentage ${var.instance_refresh.min_healthy_percentage} and max_healthy_percentage ${var.instance_refresh.max_healthy_percentage}. Allowed: min 0 to 100, max 100 to 200."
  }

  # V24
  validation {
    condition     = var.instance_refresh.max_healthy_percentage - var.instance_refresh.min_healthy_percentage <= 100
    error_message = "instance_refresh has min_healthy_percentage ${var.instance_refresh.min_healthy_percentage} and max_healthy_percentage ${var.instance_refresh.max_healthy_percentage} (spread ${var.instance_refresh.max_healthy_percentage - var.instance_refresh.min_healthy_percentage}). Allowed: max_healthy_percentage - min_healthy_percentage at most 100."
  }

  # V24
  validation {
    condition     = var.instance_refresh.checkpoint_delay == null || try(var.instance_refresh.checkpoint_delay >= 0 && var.instance_refresh.checkpoint_delay <= 172800 && floor(var.instance_refresh.checkpoint_delay) == var.instance_refresh.checkpoint_delay, false)
    error_message = "instance_refresh.checkpoint_delay is ${jsonencode(var.instance_refresh.checkpoint_delay)}. Allowed: null or whole seconds from 0 to 172800 (48 hours)."
  }

  # V24
  validation {
    condition     = var.instance_refresh.checkpoint_delay == null || var.instance_refresh.checkpoint_percentages != null
    error_message = "instance_refresh.checkpoint_delay is ${jsonencode(var.instance_refresh.checkpoint_delay)} with checkpoint_percentages null. Allowed: checkpoint_delay only together with checkpoint_percentages."
  }

  # V24
  validation {
    condition = var.instance_refresh.checkpoint_percentages == null || try(
      length(var.instance_refresh.checkpoint_percentages) >= 1 &&
      var.instance_refresh.checkpoint_percentages[length(var.instance_refresh.checkpoint_percentages) - 1] == 100 &&
      alltrue([for index, value in var.instance_refresh.checkpoint_percentages : value >= 1 && (index == 0 || value > var.instance_refresh.checkpoint_percentages[max(index - 1, 0)])]),
    false)
    error_message = "instance_refresh.checkpoint_percentages is ${jsonencode(var.instance_refresh.checkpoint_percentages)}. Allowed: null or a strictly ascending list of percentages from 1 that ends in 100."
  }

  # V24
  validation {
    condition     = contains(["Refresh", "Ignore", "Wait"], var.instance_refresh.scale_in_protected_instances) && contains(["Terminate", "Ignore", "Wait"], var.instance_refresh.standby_instances)
    error_message = "instance_refresh has scale_in_protected_instances ${jsonencode(var.instance_refresh.scale_in_protected_instances)} and standby_instances ${jsonencode(var.instance_refresh.standby_instances)}. Allowed: scale_in_protected_instances Refresh, Ignore or Wait; standby_instances Terminate, Ignore or Wait."
  }
}

variable "warm_pool" {
  description = "Warm pool of pre-initialized instances. Off by default (create = false): stopped instances still pay for EBS, and instances enter the pool without waiting for user data. pool_state Stopped (default) or Running (Hibernated is not supported). min_size >= 0. reuse_on_scale_in returns instances to the pool on scale in. Not allowed with a Spot share."
  type = object({
    create                      = optional(bool, false)
    pool_state                  = optional(string, "Stopped")
    min_size                    = optional(number, 0)
    max_group_prepared_capacity = optional(number)
    reuse_on_scale_in           = optional(bool, false)
  })
  default  = {}
  nullable = false

  # V25
  validation {
    condition     = !var.warm_pool.create || var.purchase.on_demand_percentage_above_base == null || var.purchase.on_demand_percentage_above_base == 100
    error_message = "warm_pool.create is true with purchase.on_demand_percentage_above_base ${jsonencode(var.purchase.on_demand_percentage_above_base)}. Allowed: a warm pool only on a pure On-Demand group (percentage null or 100); warm pools do not support Spot Instances."
  }

  # V25
  validation {
    condition     = contains(["Stopped", "Running"], var.warm_pool.pool_state)
    error_message = "warm_pool.pool_state is ${jsonencode(var.warm_pool.pool_state)}. Allowed: Stopped or Running (Hibernated needs hibernation options in the launch template, which this module does not expose)."
  }

  # V25
  validation {
    condition     = var.warm_pool.min_size >= 0 && floor(var.warm_pool.min_size) == var.warm_pool.min_size
    error_message = "warm_pool.min_size is ${var.warm_pool.min_size}. Allowed: a whole number >= 0."
  }
}

variable "backup" {
  description = "EBS backup through storage/backup (on by default). vault = \"create\" (default) creates a vault encrypted with kms_key_arn; \"existing\" uses vault_arn. One daily rule (schedule cron(0 5 ? * * *) UTC) keeps recovery points retention_days (35). Volumes are selected by the tag Backup = <rendered>, which the launch template puts on volumes only. copy_to_vault_arn copies each recovery point to another vault (off by default). Stateless fleets can set create = false."
  type = object({
    create            = optional(bool, true)
    vault             = optional(string, "create")
    vault_arn         = optional(string)
    retention_days    = optional(number, 35)
    schedule          = optional(string, "cron(0 5 ? * * *)")
    copy_to_vault_arn = optional(string)
  })
  default  = {}
  nullable = false

  # V29
  validation {
    condition     = contains(["create", "existing"], var.backup.vault) && (var.backup.vault == "existing" ? var.backup.vault_arn != null : var.backup.vault_arn == null)
    error_message = "backup.vault is ${jsonencode(var.backup.vault)} with vault_arn ${jsonencode(var.backup.vault_arn)}. Allowed: vault = \"create\" with no vault_arn, or vault = \"existing\" with the vault_arn of an existing vault."
  }

  # V29
  validation {
    condition     = var.backup.retention_days >= 1 && floor(var.backup.retention_days) == var.backup.retention_days
    error_message = "backup.retention_days is ${var.backup.retention_days}. Allowed: a whole number of days >= 1."
  }

  # V29
  validation {
    condition     = can(regex("^cron\\(.+\\)$", var.backup.schedule))
    error_message = "backup.schedule is ${jsonencode(var.backup.schedule)}. Allowed: a cron(...) expression, for example cron(0 5 ? * * *)."
  }

  # V29
  validation {
    condition     = alltrue([for arn in compact([var.backup.vault_arn, var.backup.copy_to_vault_arn]) : can(regex("^arn:aws[a-z-]*:backup:[a-z0-9-]+:[0-9]{12}:backup-vault:[A-Za-z0-9_-]{2,50}$", arn))])
    error_message = "backup has vault_arn ${jsonencode(var.backup.vault_arn)} and copy_to_vault_arn ${jsonencode(var.backup.copy_to_vault_arn)}. Allowed: null or a Backup vault ARN (arn:<partition>:backup:<region>:<account>:backup-vault:<name>)."
  }
}

variable "alarms" {
  description = "CloudWatch alarms, off by default. Set create = true to create them. disabled skips single alarm keys. Keys: in_service_instances_low, max_capacity_reached, status_check_failed, cpu_high (see the README)."
  type = object({
    create        = optional(bool, false)
    sns_topic_arn = optional(string, null)
    disabled      = optional(set(string), [])
    thresholds    = optional(map(number), {})
  })
  default  = {}
  nullable = false

  # V31
  validation {
    condition     = alltrue([for key in keys(var.alarms.thresholds) : contains(["in_service_instances_low", "max_capacity_reached", "status_check_failed", "cpu_high"], key)])
    error_message = "alarms.thresholds has unknown keys ${jsonencode([for key in keys(var.alarms.thresholds) : key if !contains(["in_service_instances_low", "max_capacity_reached", "status_check_failed", "cpu_high"], key)])}. Allowed: in_service_instances_low, max_capacity_reached, status_check_failed, cpu_high."
  }

  # V31
  validation {
    condition     = alltrue([for key in var.alarms.disabled : contains(["in_service_instances_low", "max_capacity_reached", "status_check_failed", "cpu_high"], key)])
    error_message = "alarms.disabled has unknown keys ${jsonencode([for key in var.alarms.disabled : key if !contains(["in_service_instances_low", "max_capacity_reached", "status_check_failed", "cpu_high"], key)])}. Allowed: in_service_instances_low, max_capacity_reached, status_check_failed, cpu_high."
  }

  # V31
  validation {
    condition     = !var.alarms.create || contains(var.group.group_metrics, "GroupInServiceInstances") || (contains(var.alarms.disabled, "in_service_instances_low") && contains(var.alarms.disabled, "max_capacity_reached"))
    error_message = "alarms.create is true and group.group_metrics ${jsonencode(var.group.group_metrics)} does not enable GroupInServiceInstances, which the in_service_instances_low and max_capacity_reached alarms read. Allowed: add GroupInServiceInstances to group.group_metrics, or disable both alarm keys."
  }
}
