variable "application" {
  description = "First part of the name <application>-<environment>-<name>. A change replaces the group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
  }

  validation {
    condition     = !startswith(lower(var.application), "sg-")
    error_message = "application must not start with sg-, which AWS does not allow in a group name. Got \"${var.application}\"."
  }
}

variable "environment" {
  description = "Environment label: sandbox, dev, test, qa, uat, staging, preprod or prod. No default depends on it. A change replaces the group."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod"], var.environment)
    error_message = "environment must be sandbox, dev, test, qa, uat, staging, preprod or prod. Got \"${var.environment}\"."
  }
}

variable "name" {
  description = "Last part of the name <application>-<environment>-<name>. A change replaces the group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 128
    error_message = "The rendered name <application>-<environment>-<name> must be at most 128 characters, which leaves room for the rule key in the Name tag. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
  }
}

variable "tags" {
  description = "Additional tags. At most 46. The governance tags Application, Environment, Name and ManagedBy always win."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = length(var.tags) <= 46
    error_message = "tags allows at most 46 entries (AWS takes 50 tags and the 4 governance tags use the rest). Got ${length(var.tags)}."
  }

  validation {
    condition     = alltrue([for key, value in var.tags : can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false)])
    error_message = "tags keys must be 1 to 128 letters, digits, spaces and + = . _ : / @ -, and values at most 256 characters. Invalid keys: ${join(", ", [for key, value in var.tags : key if !(can(regex("^[a-zA-Z0-9 +=._:/@-]{1,128}$", key)) && try(length(value) <= 256, false))])}."
  }

  validation {
    condition     = alltrue([for key in keys(var.tags) : !startswith(lower(key), "aws:")])
    error_message = "tags keys must not start with aws: in any case (reserved by AWS). Invalid: ${join(", ", [for key in keys(var.tags) : key if startswith(lower(key), "aws:")])}."
  }
}

variable "vpc_id" {
  description = "ID of the VPC of the group, for example module.vpc.id. A change replaces the group."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id is \"${var.vpc_id}\". Allowed: a VPC ID such as vpc-0123456789abcdef0."
  }
}

variable "description" {
  description = "Description of the group. The default is the rendered name. AWS cannot change it, so a change replaces the group."
  type        = string
  default     = null

  validation {
    condition     = var.description == null ? true : can(regex("^[A-Za-z0-9 ._:/()#,@\\[\\]+=&;{}!$*-]{1,255}$", var.description))
    error_message = "description is \"${coalesce(var.description, "null")}\". Allowed: 1 to 255 letters, digits, spaces and ._-:/()#,@[]+=&;{}!$*."
  }
}

variable "ingress" {
  description = "Inbound rules by a key of your choice; no rule by default. Each has exactly one source: cidr_ipv4, cidr_ipv6, prefix_list_id, security_group_id or self = true."
  type = map(object({
    cidr_ipv4         = optional(string)
    cidr_ipv6         = optional(string)
    prefix_list_id    = optional(string)
    security_group_id = optional(string)
    self              = optional(bool, false)
    protocol          = optional(string, "tcp")
    from_port         = optional(number)
    to_port           = optional(number)
    description       = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.ingress) : can(regex("^[A-Za-z0-9_.-]{1,64}$", key))])
    error_message = "ingress keys must be 1 to 64 letters, digits and _ . -. Invalid keys: ${join(", ", [for key in keys(var.ingress) : key if !can(regex("^[A-Za-z0-9_.-]{1,64}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule != null])
    error_message = "ingress has a rule that is null. Leave the key out instead."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : length([for given in [rule.cidr_ipv4 != null, rule.cidr_ipv6 != null, rule.prefix_list_id != null, rule.security_group_id != null, rule.self] : given if given]) == 1])
    error_message = "ingress: each rule needs exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, security_group_id and self = true. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : length([for given in [rule.cidr_ipv4 != null, rule.cidr_ipv6 != null, rule.prefix_list_id != null, rule.security_group_id != null, rule.self] : given if given]) == 1)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : rule.cidr_ipv4 == null ? true : !strcontains(rule.cidr_ipv4, ":") && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false)])
    error_message = "ingress: cidr_ipv4 must be an IPv4 range with no host bits set, such as 10.0.0.0/16. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : rule.cidr_ipv4 == null ? true : !strcontains(rule.cidr_ipv4, ":") && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false)])
    error_message = "ingress: cidr_ipv6 must be an IPv6 range in short lowercase form with no host bits set, such as 2001:db8::/32. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", rule.prefix_list_id))])
    error_message = "ingress: prefix_list_id must be a prefix list ID such as pl-0123456789abcdef0. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", rule.prefix_list_id)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : rule.security_group_id == null ? true : can(regex("^([0-9]{12}/)?sg-[0-9a-f]+$", rule.security_group_id))])
    error_message = "ingress: security_group_id must be sg-..., or <account ID>/sg-... for a group of another account. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : rule.security_group_id == null ? true : can(regex("^([0-9]{12}/)?sg-[0-9a-f]+$", rule.security_group_id)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6", "-1"], rule.protocol) || (can(regex("^(0|[1-9][0-9]{0,2})$", rule.protocol)) && !contains(["1", "6", "17", "58"], rule.protocol) && try(tonumber(rule.protocol) <= 255, false))])
    error_message = "ingress: protocol must be tcp, udp, icmp, icmpv6, -1 (all) or another protocol number up to 255. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6", "-1"], rule.protocol) || (can(regex("^(0|[1-9][0-9]{0,2})$", rule.protocol)) && !contains(["1", "6", "17", "58"], rule.protocol) && try(tonumber(rule.protocol) <= 255, false)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : !contains(["tcp", "udp"], rule.protocol) ? true : try(rule.from_port >= 0 && rule.from_port <= 65535 && floor(rule.from_port) == rule.from_port && (rule.to_port == null ? true : rule.to_port >= rule.from_port && rule.to_port <= 65535 && floor(rule.to_port) == rule.to_port), false)])
    error_message = "ingress: tcp and udp need from_port from 0 to 65535. to_port is from_port or higher, and defaults to from_port. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : !contains(["tcp", "udp"], rule.protocol) ? true : try(rule.from_port >= 0 && rule.from_port <= 65535 && floor(rule.from_port) == rule.from_port && (rule.to_port == null ? true : rule.to_port >= rule.from_port && rule.to_port <= 65535 && floor(rule.to_port) == rule.to_port), false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : !contains(["icmp", "icmpv6"], rule.protocol) ? true : alltrue([for port in [rule.from_port, rule.to_port] : port == null ? true : port >= -1 && port <= 255 && floor(port) == port]) && (coalesce(rule.from_port, -1) != -1 || coalesce(rule.to_port, -1) == -1)])
    error_message = "ingress: for icmp and icmpv6, from_port is the type and to_port the code, from -1 (all, the default) to 255. A code needs a type. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : !contains(["icmp", "icmpv6"], rule.protocol) ? true : alltrue([for port in [rule.from_port, rule.to_port] : port == null ? true : port >= -1 && port <= 255 && floor(port) == port]) && (coalesce(rule.from_port, -1) != -1 || coalesce(rule.to_port, -1) == -1))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6"], rule.protocol) ? true : rule.from_port == null && rule.to_port == null])
    error_message = "ingress: protocol -1 and protocol numbers take no from_port and to_port. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6"], rule.protocol) ? true : rule.from_port == null && rule.to_port == null)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.ingress) : rule == null ? true : rule.description == null ? true : can(regex("^[A-Za-z0-9 ._:/()#,@\\[\\]+=&;{}!$*-]{0,255}$", rule.description))])
    error_message = "ingress: description takes at most 255 letters, digits, spaces and ._-:/()#,@[]+=&;{}!$*. Invalid keys: ${join(", ", [for key, rule in var.ingress : key if !(rule == null ? true : rule.description == null ? true : can(regex("^[A-Za-z0-9 ._:/()#,@\\[\\]+=&;{}!$*-]{0,255}$", rule.description)))])}."
  }

  validation {
    condition     = length(distinct([for key, rule in var.ingress : rule == null ? key : jsonencode([rule.protocol, contains(["icmp", "icmpv6"], rule.protocol) ? [coalesce(rule.from_port, -1), coalesce(rule.to_port, -1)] : [rule.from_port, try(coalesce(rule.to_port, rule.from_port), null)], rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.security_group_id, rule.self])])) == length(var.ingress)
    error_message = "ingress has two rules with the same protocol, ports and source. AWS refuses the second one."
  }
}

variable "egress" {
  description = "Outbound rules by a key of your choice; no rule by default. Each has exactly one destination: cidr_ipv4, cidr_ipv6, prefix_list_id, security_group_id or self = true."
  type = map(object({
    cidr_ipv4         = optional(string)
    cidr_ipv6         = optional(string)
    prefix_list_id    = optional(string)
    security_group_id = optional(string)
    self              = optional(bool, false)
    protocol          = optional(string, "tcp")
    from_port         = optional(number)
    to_port           = optional(number)
    description       = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for key in keys(var.egress) : can(regex("^[A-Za-z0-9_.-]{1,64}$", key))])
    error_message = "egress keys must be 1 to 64 letters, digits and _ . -. Invalid keys: ${join(", ", [for key in keys(var.egress) : key if !can(regex("^[A-Za-z0-9_.-]{1,64}$", key))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule != null])
    error_message = "egress has a rule that is null. Leave the key out instead."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : length([for given in [rule.cidr_ipv4 != null, rule.cidr_ipv6 != null, rule.prefix_list_id != null, rule.security_group_id != null, rule.self] : given if given]) == 1])
    error_message = "egress: each rule needs exactly one of cidr_ipv4, cidr_ipv6, prefix_list_id, security_group_id and self = true. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : length([for given in [rule.cidr_ipv4 != null, rule.cidr_ipv6 != null, rule.prefix_list_id != null, rule.security_group_id != null, rule.self] : given if given]) == 1)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : rule.cidr_ipv4 == null ? true : !strcontains(rule.cidr_ipv4, ":") && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false)])
    error_message = "egress: cidr_ipv4 must be an IPv4 range with no host bits set, such as 10.0.0.0/16. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : rule.cidr_ipv4 == null ? true : !strcontains(rule.cidr_ipv4, ":") && try(cidrsubnet(rule.cidr_ipv4, 0, 0) == rule.cidr_ipv4, false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false)])
    error_message = "egress: cidr_ipv6 must be an IPv6 range in short lowercase form with no host bits set, such as 2001:db8::/32. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : rule.cidr_ipv6 == null ? true : strcontains(rule.cidr_ipv6, ":") && try(cidrsubnet(rule.cidr_ipv6, 0, 0) == rule.cidr_ipv6, false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", rule.prefix_list_id))])
    error_message = "egress: prefix_list_id must be a prefix list ID such as pl-0123456789abcdef0. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : rule.prefix_list_id == null ? true : can(regex("^pl-[0-9a-f]+$", rule.prefix_list_id)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : rule.security_group_id == null ? true : can(regex("^([0-9]{12}/)?sg-[0-9a-f]+$", rule.security_group_id))])
    error_message = "egress: security_group_id must be sg-..., or <account ID>/sg-... for a group of another account. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : rule.security_group_id == null ? true : can(regex("^([0-9]{12}/)?sg-[0-9a-f]+$", rule.security_group_id)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6", "-1"], rule.protocol) || (can(regex("^(0|[1-9][0-9]{0,2})$", rule.protocol)) && !contains(["1", "6", "17", "58"], rule.protocol) && try(tonumber(rule.protocol) <= 255, false))])
    error_message = "egress: protocol must be tcp, udp, icmp, icmpv6, -1 (all) or another protocol number up to 255. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6", "-1"], rule.protocol) || (can(regex("^(0|[1-9][0-9]{0,2})$", rule.protocol)) && !contains(["1", "6", "17", "58"], rule.protocol) && try(tonumber(rule.protocol) <= 255, false)))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : !contains(["tcp", "udp"], rule.protocol) ? true : try(rule.from_port >= 0 && rule.from_port <= 65535 && floor(rule.from_port) == rule.from_port && (rule.to_port == null ? true : rule.to_port >= rule.from_port && rule.to_port <= 65535 && floor(rule.to_port) == rule.to_port), false)])
    error_message = "egress: tcp and udp need from_port from 0 to 65535. to_port is from_port or higher, and defaults to from_port. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : !contains(["tcp", "udp"], rule.protocol) ? true : try(rule.from_port >= 0 && rule.from_port <= 65535 && floor(rule.from_port) == rule.from_port && (rule.to_port == null ? true : rule.to_port >= rule.from_port && rule.to_port <= 65535 && floor(rule.to_port) == rule.to_port), false))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : !contains(["icmp", "icmpv6"], rule.protocol) ? true : alltrue([for port in [rule.from_port, rule.to_port] : port == null ? true : port >= -1 && port <= 255 && floor(port) == port]) && (coalesce(rule.from_port, -1) != -1 || coalesce(rule.to_port, -1) == -1)])
    error_message = "egress: for icmp and icmpv6, from_port is the type and to_port the code, from -1 (all, the default) to 255. A code needs a type. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : !contains(["icmp", "icmpv6"], rule.protocol) ? true : alltrue([for port in [rule.from_port, rule.to_port] : port == null ? true : port >= -1 && port <= 255 && floor(port) == port]) && (coalesce(rule.from_port, -1) != -1 || coalesce(rule.to_port, -1) == -1))])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6"], rule.protocol) ? true : rule.from_port == null && rule.to_port == null])
    error_message = "egress: protocol -1 and protocol numbers take no from_port and to_port. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : contains(["tcp", "udp", "icmp", "icmpv6"], rule.protocol) ? true : rule.from_port == null && rule.to_port == null)])}."
  }

  validation {
    condition     = alltrue([for rule in values(var.egress) : rule == null ? true : rule.description == null ? true : can(regex("^[A-Za-z0-9 ._:/()#,@\\[\\]+=&;{}!$*-]{0,255}$", rule.description))])
    error_message = "egress: description takes at most 255 letters, digits, spaces and ._-:/()#,@[]+=&;{}!$*. Invalid keys: ${join(", ", [for key, rule in var.egress : key if !(rule == null ? true : rule.description == null ? true : can(regex("^[A-Za-z0-9 ._:/()#,@\\[\\]+=&;{}!$*-]{0,255}$", rule.description)))])}."
  }

  validation {
    condition     = length(distinct([for key, rule in var.egress : rule == null ? key : jsonencode([rule.protocol, contains(["icmp", "icmpv6"], rule.protocol) ? [coalesce(rule.from_port, -1), coalesce(rule.to_port, -1)] : [rule.from_port, try(coalesce(rule.to_port, rule.from_port), null)], rule.cidr_ipv4, rule.cidr_ipv6, rule.prefix_list_id, rule.security_group_id, rule.self])])) == length(var.egress)
    error_message = "egress has two rules with the same protocol, ports and destination. AWS refuses the second one."
  }
}

variable "rules_exclusive" {
  description = "true removes every rule of the group that is not in ingress and egress, such as a rule made by hand or by another tool."
  type        = bool
  default     = false
  nullable    = false
}

variable "vpc_associations" {
  description = "More VPCs that use the group, as label to VPC ID. Same Region, not a default VPC."
  type        = map(string)
  default     = {}
  nullable    = false

  validation {
    condition     = alltrue([for key, id in var.vpc_associations : can(regex("^[A-Za-z0-9_.-]+$", key)) && can(regex("^vpc-[0-9a-f]+$", id))])
    error_message = "vpc_associations must map a label of letters, digits and _ . - to a VPC ID such as vpc-0123456789abcdef0. Invalid keys: ${join(", ", [for key, id in var.vpc_associations : key if !(can(regex("^[A-Za-z0-9_.-]+$", key)) && can(regex("^vpc-[0-9a-f]+$", id)))])}."
  }

  validation {
    condition     = length(distinct(values(var.vpc_associations))) == length(var.vpc_associations) && !contains(values(var.vpc_associations), var.vpc_id)
    error_message = "vpc_associations must name each VPC once, and not vpc_id, the VPC of the group."
  }
}
