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
  description = "Last part of the name <application>-<environment>-<name>, which is the Name tag of the peering connection on both sides."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+$", var.name))
    error_message = "name must be non-empty and contain only letters, digits and _ . -. Got \"${var.name}\"."
  }

  validation {
    condition     = length(var.application) + length(var.environment) + length(var.name) + 2 <= 255
    error_message = "The rendered name <application>-<environment>-<name> must be at most 255 characters, the limit of a tag value. Got ${length(var.application) + length(var.environment) + length(var.name) + 2}."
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

variable "requester" {
  description = "The VPC that asks for the peering, in the account of the aws provider. vpc_id; cidr_blocks, all its IPv4 ranges; ipv6_cidr_blocks, its IPv6 ranges, only when IPv6 should go over the peering or be checked. region: default the Region of the provider. routes: route_table_ids of this VPC, by a key that you choose, get a route to every range of the other VPC; destination_cidr_blocks and destination_ipv6_cidr_blocks limit them to parts of those ranges, and [] means no route for that family. Changing vpc_id or region replaces the connection."
  type = object({
    vpc_id           = string
    cidr_blocks      = list(string)
    ipv6_cidr_blocks = optional(list(string), [])
    region           = optional(string, null)
    routes = optional(object({
      route_table_ids              = optional(map(string), {})
      destination_cidr_blocks      = optional(list(string), null)
      destination_ipv6_cidr_blocks = optional(list(string), null)
    }), {})
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.requester.vpc_id))
    error_message = "requester.vpc_id must be a VPC ID such as vpc-0123456789abcdef0. Got \"${coalesce(var.requester.vpc_id, "null")}\"."
  }

  validation {
    condition     = var.requester.region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.requester.region))
    error_message = "requester.region must be a Region name such as eu-west-1. Got \"${coalesce(var.requester.region, "null")}\"."
  }

  validation {
    condition     = try(length(var.requester.cidr_blocks) > 0 && length(distinct(var.requester.cidr_blocks)) == length(var.requester.cidr_blocks) && alltrue([for cidr in var.requester.cidr_blocks : can(cidrnetmask(cidr)) && "${cidrhost(cidr, 0)}/${split("/", cidr)[1]}" == cidr]), false)
    error_message = "requester.cidr_blocks must have at least one IPv4 range, each one once, written as a network address such as 10.0.0.0/16."
  }

  validation {
    condition     = try(length(distinct(var.requester.ipv6_cidr_blocks)) == length(var.requester.ipv6_cidr_blocks) && alltrue([for cidr in var.requester.ipv6_cidr_blocks : !can(cidrnetmask(cidr)) && "${cidrhost(cidr, 0)}/${split("/", cidr)[1]}" == cidr]), false)
    error_message = "requester.ipv6_cidr_blocks must be IPv6 ranges, each one once, written as a short lowercase network address such as 2001:db8:1234:1a00::/56."
  }

  validation {
    condition     = try(alltrue([for id in values(var.requester.routes.route_table_ids) : can(regex("^rtb-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)
    error_message = "requester.routes.route_table_ids must be route table IDs such as rtb-0123456789abcdef0."
  }

  validation {
    condition     = try(length(distinct(values(var.requester.routes.route_table_ids))) == length(var.requester.routes.route_table_ids), true)
    error_message = "requester.routes.route_table_ids has the same route table twice. AWS takes one route for each range in a table."
  }
}

variable "accepter" {
  description = "The other VPC, reached with the aws.accepter provider. The same fields as requester. region: default the Region of aws.accepter. accept = false leaves the other side alone: its owner accepts by hand and adds the routes, account_id and vpc_id say who it is, and region defaults to the Region of the requester. Changing vpc_id, region or account_id replaces the connection."
  type = object({
    vpc_id           = string
    cidr_blocks      = list(string)
    ipv6_cidr_blocks = optional(list(string), [])
    region           = optional(string, null)
    routes = optional(object({
      route_table_ids              = optional(map(string), {})
      destination_cidr_blocks      = optional(list(string), null)
      destination_ipv6_cidr_blocks = optional(list(string), null)
    }), {})
    account_id = optional(string, null)
    accept     = optional(bool, true)
  })
  nullable = false

  validation {
    condition     = can(regex("^vpc-([0-9a-f]{8}|[0-9a-f]{17})$", var.accepter.vpc_id))
    error_message = "accepter.vpc_id must be a VPC ID such as vpc-0123456789abcdef0. Got \"${coalesce(var.accepter.vpc_id, "null")}\"."
  }

  validation {
    condition     = var.accepter.region == null ? true : can(regex("^[a-z]{2}(-[a-z]+)+-[0-9]$", var.accepter.region))
    error_message = "accepter.region must be a Region name such as eu-west-1. Got \"${coalesce(var.accepter.region, "null")}\"."
  }

  validation {
    condition     = try(length(var.accepter.cidr_blocks) > 0 && length(distinct(var.accepter.cidr_blocks)) == length(var.accepter.cidr_blocks) && alltrue([for cidr in var.accepter.cidr_blocks : can(cidrnetmask(cidr)) && "${cidrhost(cidr, 0)}/${split("/", cidr)[1]}" == cidr]), false)
    error_message = "accepter.cidr_blocks must have at least one IPv4 range, each one once, written as a network address such as 10.0.0.0/16."
  }

  validation {
    condition     = try(length(distinct(var.accepter.ipv6_cidr_blocks)) == length(var.accepter.ipv6_cidr_blocks) && alltrue([for cidr in var.accepter.ipv6_cidr_blocks : !can(cidrnetmask(cidr)) && "${cidrhost(cidr, 0)}/${split("/", cidr)[1]}" == cidr]), false)
    error_message = "accepter.ipv6_cidr_blocks must be IPv6 ranges, each one once, written as a short lowercase network address such as 2001:db8:1234:1a00::/56."
  }

  validation {
    condition     = try(alltrue([for id in values(var.accepter.routes.route_table_ids) : can(regex("^rtb-([0-9a-f]{8}|[0-9a-f]{17})$", id))]), false)
    error_message = "accepter.routes.route_table_ids must be route table IDs such as rtb-0123456789abcdef0."
  }

  validation {
    condition     = try(length(distinct(values(var.accepter.routes.route_table_ids))) == length(var.accepter.routes.route_table_ids), true)
    error_message = "accepter.routes.route_table_ids has the same route table twice. AWS takes one route for each range in a table."
  }

  validation {
    condition     = var.accepter.vpc_id != var.requester.vpc_id
    error_message = "accepter.vpc_id and requester.vpc_id are the same VPC. A peering connects two VPCs."
  }

  validation {
    condition     = var.accepter.account_id == null ? true : can(regex("^[0-9]{12}$", var.accepter.account_id))
    error_message = "accepter.account_id must be a 12-digit account ID. Got \"${coalesce(var.accepter.account_id, "null")}\"."
  }

  validation {
    condition     = var.accepter.accept ? var.accepter.account_id == null : var.accepter.account_id != null
    error_message = "accepter.account_id is only for accept = false, and needed there. With accept = true the module reads the account from the aws.accepter provider."
  }

  validation {
    condition     = var.accepter.accept ? true : length(var.accepter.routes.route_table_ids) == 0
    error_message = "accepter.routes needs accept = true: without it the module changes nothing in the account of the accepter. Its owner adds the routes."
  }

  validation {
    condition = !anytrue(flatten([
      for own in try(concat(var.requester.cidr_blocks, var.requester.ipv6_cidr_blocks), []) : [
        for other in try(concat(var.accepter.cidr_blocks, var.accepter.ipv6_cidr_blocks), []) : try(
          cidrhost("${split("/", own)[0]}/${min(split("/", own)[1], split("/", other)[1])}", 0) == cidrhost("${split("/", other)[0]}/${min(split("/", own)[1], split("/", other)[1])}", 0),
          false
        )
      ]
    ]))
    error_message = "The ranges of the two VPCs overlap. AWS refuses a peering when any IPv4 or IPv6 range of one VPC overlaps a range of the other, also a range that you do not route."
  }

  validation {
    condition = var.requester.routes.destination_cidr_blocks == null ? true : try(length(distinct(var.requester.routes.destination_cidr_blocks)) == length(var.requester.routes.destination_cidr_blocks) && alltrue([
      for destination in var.requester.routes.destination_cidr_blocks : anytrue([
        for range in var.accepter.cidr_blocks : try(
          "${cidrhost(destination, 0)}/${split("/", destination)[1]}" == destination &&
          tonumber(split("/", destination)[1]) >= tonumber(split("/", range)[1]) &&
          "${cidrhost("${split("/", destination)[0]}/${split("/", range)[1]}", 0)}/${split("/", range)[1]}" == range,
          false
        )
      ])
    ]), false)
    error_message = "requester.routes.destination_cidr_blocks must be IPv4 ranges inside accepter.cidr_blocks, each one once. A peering reaches only the other VPC, never its internet, NAT, VPN or endpoints."
  }

  validation {
    condition = var.requester.routes.destination_ipv6_cidr_blocks == null ? true : try(length(distinct(var.requester.routes.destination_ipv6_cidr_blocks)) == length(var.requester.routes.destination_ipv6_cidr_blocks) && alltrue([
      for destination in var.requester.routes.destination_ipv6_cidr_blocks : anytrue([
        for range in var.accepter.ipv6_cidr_blocks : try(
          "${cidrhost(destination, 0)}/${split("/", destination)[1]}" == destination &&
          tonumber(split("/", destination)[1]) >= tonumber(split("/", range)[1]) &&
          "${cidrhost("${split("/", destination)[0]}/${split("/", range)[1]}", 0)}/${split("/", range)[1]}" == range,
          false
        )
      ])
    ]), false)
    error_message = "requester.routes.destination_ipv6_cidr_blocks must be IPv6 ranges inside accepter.ipv6_cidr_blocks, each one once. A peering reaches only the other VPC, never its internet, NAT, VPN or endpoints."
  }

  validation {
    condition = var.accepter.routes.destination_cidr_blocks == null ? true : try(length(distinct(var.accepter.routes.destination_cidr_blocks)) == length(var.accepter.routes.destination_cidr_blocks) && alltrue([
      for destination in var.accepter.routes.destination_cidr_blocks : anytrue([
        for range in var.requester.cidr_blocks : try(
          "${cidrhost(destination, 0)}/${split("/", destination)[1]}" == destination &&
          tonumber(split("/", destination)[1]) >= tonumber(split("/", range)[1]) &&
          "${cidrhost("${split("/", destination)[0]}/${split("/", range)[1]}", 0)}/${split("/", range)[1]}" == range,
          false
        )
      ])
    ]), false)
    error_message = "accepter.routes.destination_cidr_blocks must be IPv4 ranges inside requester.cidr_blocks, each one once. A peering reaches only the other VPC, never its internet, NAT, VPN or endpoints."
  }

  validation {
    condition = var.accepter.routes.destination_ipv6_cidr_blocks == null ? true : try(length(distinct(var.accepter.routes.destination_ipv6_cidr_blocks)) == length(var.accepter.routes.destination_ipv6_cidr_blocks) && alltrue([
      for destination in var.accepter.routes.destination_ipv6_cidr_blocks : anytrue([
        for range in var.requester.ipv6_cidr_blocks : try(
          "${cidrhost(destination, 0)}/${split("/", destination)[1]}" == destination &&
          tonumber(split("/", destination)[1]) >= tonumber(split("/", range)[1]) &&
          "${cidrhost("${split("/", destination)[0]}/${split("/", range)[1]}", 0)}/${split("/", range)[1]}" == range,
          false
        )
      ])
    ]), false)
    error_message = "accepter.routes.destination_ipv6_cidr_blocks must be IPv6 ranges inside requester.ipv6_cidr_blocks, each one once. A peering reaches only the other VPC, never its internet, NAT, VPN or endpoints."
  }
}

variable "dns_resolution" {
  description = "Off by default. Public DNS names of instances of one VPC then give private addresses in the other one, on both sides. Both VPCs need DNS resolution and DNS hostnames. With accept = false only the side of the requester is set, and only after the owner has accepted."
  type        = bool
  default     = false
  nullable    = false
}
