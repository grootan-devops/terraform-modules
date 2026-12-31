variable "application" {
  description = "First part of the name <application>-<environment>-<name>."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.application))
    error_message = "application must be non-empty and contain only letters, digits and _ . -. Got \"${var.application}\"."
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
  description = "Last part of the name <application>-<environment>-<name>. Changing it renames in place."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 256
    error_message = "The rendered name <application>-<environment>-<name> must be at most 256 characters. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "transit_gateway_id" {
  description = "ID of the transit gateway, from the id output of network/transit-gateway/hub. In another account, the hub must first be shared with this one by security/ram. Changing it replaces the attachment."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^tgw-[0-9a-f]{8,17}$", var.transit_gateway_id))
    error_message = "transit_gateway_id must be the ID of a transit gateway, such as tgw-0123456789abcdef0. Got \"${var.transit_gateway_id}\"."
  }
}

variable "vpc_id" {
  description = "ID of the VPC to connect. Changing it replaces the attachment."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^vpc-[0-9a-f]{8,17}$", var.vpc_id))
    error_message = "vpc_id must be the ID of a VPC, such as vpc-0123456789abcdef0. Got \"${var.vpc_id}\"."
  }
}

variable "subnet_ids" {
  description = "One subnet for each zone, by zone name, such as { eu-west-1a = \"subnet-...\" }. Best a small /28 of its own in every zone that the VPC uses: a zone without one cannot reach the hub. No subnets with only IPv6, and none in a Local Zone."
  type        = map(string)
  nullable    = false

  validation {
    condition     = length(var.subnet_ids) >= (var.allow_single_zone ? 1 : 2)
    error_message = "subnet_ids needs subnets in at least two zones, or one with allow_single_zone = true. Got ${length(var.subnet_ids)}."
  }

  validation {
    condition     = length([for zone in keys(var.subnet_ids) : zone if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", zone))]) == 0
    error_message = "subnet_ids keys must be names of zones, such as eu-west-1a. Local Zones are not supported. Invalid keys: ${join(", ", [for zone in keys(var.subnet_ids) : zone if !can(regex("^[a-z]{2}(-[a-z]+)+-[0-9][a-z]$", zone))])}."
  }

  validation {
    condition     = length([for zone, id in var.subnet_ids : zone if !can(regex("^subnet-[0-9a-f]{8,17}$", id))]) == 0
    error_message = "subnet_ids must be IDs of subnets, such as subnet-0123456789abcdef0. Invalid keys: ${join(", ", [for zone, id in var.subnet_ids : zone if !can(regex("^subnet-[0-9a-f]{8,17}$", id))])}."
  }
}

variable "allow_single_zone" {
  description = "Allow only one zone in subnet_ids. If that zone fails, the VPC is cut off from the hub."
  type        = bool
  default     = false
  nullable    = false
}

variable "appliance_mode" {
  description = "Keep both directions of a connection in the same zone. Set it for a VPC with firewalls that all traffic passes, and leave it off for every other VPC."
  type        = bool
  default     = false
  nullable    = false
}

variable "dns_support" {
  description = "Public DNS names of instances in other VPCs on the hub resolve to private addresses. The hub must allow it too."
  type        = bool
  default     = true
  nullable    = false
}

variable "ipv6_support" {
  description = "The hub learns the IPv6 ranges of the VPC. The subnets need IPv6 ranges too."
  type        = bool
  default     = false
  nullable    = false
}

variable "security_group_referencing" {
  description = "Inbound rules in this VPC can name security groups of other VPCs on the hub. The hub must allow it too."
  type        = bool
  default     = false
  nullable    = false
}

variable "routes" {
  description = "Routes in the VPC that send traffic to the hub, none by default. Every route table gets every destination. route_table_ids and destination_prefix_list_ids are maps with labels that you write. The hub must have accepted the attachment first."
  type = object({
    route_table_ids              = optional(map(string), {})
    destination_cidr_blocks      = optional(set(string), [])
    destination_ipv6_cidr_blocks = optional(set(string), [])
    destination_prefix_list_ids  = optional(map(string), {})
  })
  default  = {}
  nullable = false

  validation {
    condition     = (length(var.routes.route_table_ids) > 0) == (length(var.routes.destination_cidr_blocks) + length(var.routes.destination_ipv6_cidr_blocks) + length(var.routes.destination_prefix_list_ids) > 0)
    error_message = "routes needs route_table_ids and at least one destination, or neither."
  }

  validation {
    condition     = length([for key in concat(keys(var.routes.route_table_ids), keys(var.routes.destination_prefix_list_ids)) : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))]) == 0
    error_message = "routes labels must have only letters, digits and _ . -, at most 64. Invalid: ${join(", ", [for key in concat(keys(var.routes.route_table_ids), keys(var.routes.destination_prefix_list_ids)) : key if !can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]{0,63}$", key))])}."
  }

  validation {
    condition     = length([for key, id in var.routes.route_table_ids : key if !can(regex("^rtb-[0-9a-f]{8,17}$", id))]) == 0
    error_message = "routes.route_table_ids must be IDs of route tables, such as rtb-0123456789abcdef0. Invalid keys: ${join(", ", [for key, id in var.routes.route_table_ids : key if !can(regex("^rtb-[0-9a-f]{8,17}$", id))])}."
  }

  validation {
    condition     = length([for cidr in var.routes.destination_cidr_blocks : 1 if try(cidrsubnet(cidr, 0, 0) != cidr || strcontains(cidr, ":"), true)]) == 0
    error_message = "routes.destination_cidr_blocks must be IPv4 network addresses, such as 10.0.0.0/8. Invalid: ${join(", ", [for cidr in var.routes.destination_cidr_blocks : coalesce(cidr, "null") if try(cidrsubnet(cidr, 0, 0) != cidr || strcontains(cidr, ":"), true)])}."
  }

  validation {
    condition     = length([for cidr in var.routes.destination_ipv6_cidr_blocks : 1 if try(cidrsubnet(cidr, 0, 0) != cidr || !strcontains(cidr, ":"), true)]) == 0
    error_message = "routes.destination_ipv6_cidr_blocks must be IPv6 network addresses in the short form, such as 2001:db8::/32. Invalid: ${join(", ", [for cidr in var.routes.destination_ipv6_cidr_blocks : coalesce(cidr, "null") if try(cidrsubnet(cidr, 0, 0) != cidr || !strcontains(cidr, ":"), true)])}."
  }

  validation {
    condition     = length([for key, id in var.routes.destination_prefix_list_ids : key if !can(regex("^pl-[0-9a-f]{8,17}$", id))]) == 0
    error_message = "routes.destination_prefix_list_ids must be IDs of prefix lists, such as pl-0123456789abcdef0. Invalid keys: ${join(", ", [for key, id in var.routes.destination_prefix_list_ids : key if !can(regex("^pl-[0-9a-f]{8,17}$", id))])}."
  }
}
